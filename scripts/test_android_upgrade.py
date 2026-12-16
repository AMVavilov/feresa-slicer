# SPDX-License-Identifier: AGPL-3.0-only
import importlib.util
from pathlib import Path
import subprocess
import unittest
from unittest.mock import call, patch

spec = importlib.util.spec_from_file_location("upgrade", Path(__file__).with_name("verify-android-upgrade.py"))
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)


class UpgradeTest(unittest.TestCase):
    adb = ["adb", "-s", "test"]
    old = (35, "10215", "2026-12-16 12:00:00")
    new = (36, *old[1:])

    def test_history_filters_other_packages_and_redacts_paths(self):
        dump = f"""Historical install sessions:
  Session 1:
    mAppPackageName={tool.PACKAGE}.instrumentation mFinalStatus=1
  Session 2:
    createdMillis=123 mAppPackageName=tech.g24.feresa
    slicer mFinalStatus=-7 mFinalMessage=INSTALL_FAILED_UPDATE_
    INCOMPATIBLE: /private/path
  Session 3:
    appPackageName={tool.PACKAGE} mFinalStatus=1 createdMillis=456
"""
        self.assertEqual(list(tool.history(dump)), [
            "createdMillis=123 status=-7 INSTALL_FAILED_UPDATE_INCOMPATIBLE",
            "createdMillis=456 status=1",
        ])

    def test_mixed_splits_missing_base_and_wrong_package(self):
        base = f"package: name='{tool.PACKAGE}' versionCode='36'"
        split = base + " split='config.ru'"
        for lines in ([split], [base, base], [base, split.replace("36", "35")],
                      [base.replace(tool.PACKAGE, "other")]):
            with self.subTest(lines=lines), patch.object(tool, "run", side_effect=lines):
                with self.assertRaises(ValueError):
                    tool.apk_version("aapt", [Path(__file__)] * len(lines))

    def test_install_only_when_older_or_explicit_baseline(self):
        for state in (None, self.new, (37, *self.new[1:])):
            with patch.object(tool, "package_state", return_value=state), \
                    patch.object(tool, "apk_version", return_value=36), patch.object(tool, "install") as install:
                with self.assertRaises(ValueError):
                    tool.upgrade(self.adb, "aapt", None, ["new"])
                install.assert_not_called()

    def test_empty_device_seeds_then_replaces(self):
        with patch.object(tool, "package_state", side_effect=[None, self.old, self.new]), \
                patch.object(tool, "apk_version", side_effect=[36, 35]), patch.object(tool, "install") as install:
            tool.upgrade(self.adb, "aapt", ["old"], ["new"])
            self.assertEqual(install.call_args_list, [call(self.adb, ["old"], False), call(self.adb, ["new"], True)])

    def test_changed_installation_identity_fails(self):
        for state in (None, self.old, (36, "other", self.old[2]), (36, self.old[1], "later")):
            with patch.object(tool, "package_state", side_effect=[self.old, state]), \
                    patch.object(tool, "apk_version", return_value=36), patch.object(tool, "install"):
                with self.assertRaises(ValueError):
                    tool.upgrade(self.adb, "aapt", None, ["new"])

    def test_signature_error_stops_without_removing_app(self):
        failure = subprocess.CompletedProcess([], 1, "Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: /private/path]")
        with patch.object(tool, "package_state", return_value=self.old), \
                patch.object(tool, "apk_version", return_value=36), patch.object(subprocess, "run", return_value=failure) as run:
            with self.assertRaisesRegex(ValueError, "^INSTALL_FAILED_UPDATE_INCOMPATIBLE") as error:
                tool.upgrade(self.adb, "aapt", None, ["base", "split"])
            self.assertNotIn("/private/path", str(error.exception))
            self.assertEqual(run.call_count, 1)
            self.assertEqual(run.call_args.args[0], [*self.adb, "install-multiple", "-r", "base", "split"])


if __name__ == "__main__":
    unittest.main()
