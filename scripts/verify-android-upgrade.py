#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-only
"""Inspect Feresa installation history, or verify an explicit in-place upgrade."""
import argparse
from pathlib import Path
import re
import subprocess
import sys

PACKAGE = "tech.g24.feresaslicer"


def history(dump):
    # dumpsys can wrap in the middle of a field. Do not log raw session data,
    # installer arguments, unrelated packages, or messages containing file paths.
    for session in re.split(r"(?m)^\s*Session \d+:\s*$", dump)[1:]:
        session = re.sub(r"\r?\n +", "", session)
        if not re.search(r"\b(?:mAppPackageName|appPackageName)=" + re.escape(PACKAGE) + r"(?=\s|$)", session):
            continue
        status = re.search(r"\bmFinalStatus=(-?\d+)\b", session)
        error = re.search(r"\b(INSTALL_(?:FAILED|PARSE_FAILED)_[A-Z0-9_]+)\b", session)
        timestamp = re.search(r"\bcreatedMillis=(\d+)\b", session)
        yield "createdMillis={} status={} {}".format(
            timestamp[1] if timestamp else "?",
            status[1] if status else "?",
            error[1] if error else "",
        ).rstrip()


def run(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT)


def package_state(adb):
    info = run(*adb, "shell", "dumpsys", "package", PACKAGE)
    if "Unable to find package" in info:
        return None
    version = re.search(r"\bversionCode=(\d+)", info)
    uid = re.search(r"^\s*(?:appId|userId)=(\d+)", info, re.M)
    first = re.search(r"^\s*firstInstallTime=(.+)", info, re.M)
    if not (version and uid and first):
        raise ValueError("No reliable installed version, app ID or first install time")
    return int(version[1]), uid[1], first[1].strip()


def apk_version(aapt, files):
    versions = set()
    bases = 0
    for path in files:
        info = run(aapt, "dump", "badging", str(path.resolve(strict=True))).splitlines()[0]
        match = re.match(r"package: name='([^']+)' versionCode='(\d+)'", info)
        if not match or match[1] != PACKAGE:
            raise ValueError("Expected Feresa APKs only")
        versions.add(int(match[2]))
        bases += " split='" not in info
    if bases != 1 or len(versions) != 1:
        raise ValueError("Provide one base and matching splits of one version")
    return versions.pop()


def install(adb, files, replace):
    command = "install" if len(files) == 1 else "install-multiple"
    args = [*adb, command, *(["-r"] if replace else []), *map(str, files)]
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if result.returncode or "Success" not in result.stdout.splitlines():
        error = re.search(r"\bINSTALL_(?:FAILED|PARSE_FAILED)_[A-Z0-9_]+", result.stdout)
        raise ValueError((error[0] if error else "Installation failed") + ". No uninstall or reset attempted.")


def upgrade(adb, aapt, previous, candidate):
    target = apk_version(aapt, candidate)
    before = package_state(adb)
    if previous:
        baseline = apk_version(aapt, previous)
        if baseline >= target or (before and before[0] != baseline):
            raise ValueError("Baseline must be older and match any existing installation")
        if not before:
            install(adb, previous, False)
            before = package_state(adb)
            if not before or before[0] != baseline:
                raise ValueError("Baseline installation failed")
    if not before or before[0] >= target:
        raise ValueError("An older installed Feresa or --previous APK is needed for an upgrade test")
    install(adb, candidate, True)
    after = package_state(adb)
    if not after or after[0] != target or before[1:] != after[1:]:
        raise ValueError("Upgrade did not preserve app ID and first install time or target version")
    print(f"PASS Feresa {before[0]} -> {target}, same app ID and first install time")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", required=True)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--aapt", default="aapt")
    parser.add_argument("--previous", type=Path, nargs="+")
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--history", action="store_true", help="Read-only, no installation")
    action.add_argument("--candidate", type=Path, nargs="+")
    args = parser.parse_args()
    adb = [args.adb, "-s", args.device]
    if args.history:
        if args.previous:
            parser.error("--history does not take APKs")
        records = list(history(run(*adb, "shell", "dumpsys", "package", "installs")))
        print("\n".join(records) or "No retained Feresa installation records")
    else:
        upgrade(adb, args.aapt, args.previous, args.candidate)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
