#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_PATH="$PROJECT_ROOT/ios/FeresaSlicer.xcodeproj"
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)-$$"
RESULTS_ROOT="${FERESA_IOS_RESULTS_DIR:-$PROJECT_ROOT/ios/build/TestResults/$RUN_ID}"
CREATED_DEVICE_IDS=""
TEMP_DERIVED_DATA_ROOT=""

if [[ -n "${FERESA_IOS_DERIVED_DATA_DIR:-}" ]]; then
    DERIVED_DATA_PATH="$FERESA_IOS_DERIVED_DATA_DIR"
else
    TEMP_DERIVED_DATA_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/feresa-ios-derived.XXXXXX")"
    DERIVED_DATA_PATH="$TEMP_DERIVED_DATA_ROOT/DerivedData"
fi

cleanup_created_devices() {
    local device_id
    for device_id in $CREATED_DEVICE_IDS; do
        xcrun simctl shutdown "$device_id" >/dev/null 2>&1 || true
        xcrun simctl delete "$device_id" >/dev/null 2>&1 || true
    done
    if [[ -n "$TEMP_DERIVED_DATA_ROOT" && -d "$TEMP_DERIVED_DATA_ROOT" ]]; then
        rm -rf "$TEMP_DERIVED_DATA_ROOT"
    fi
}

trap cleanup_created_devices EXIT

show_destinations() {
    xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme FeresaSlicer \
        -showdestinations 2>&1 || true
}

find_destination_id() {
    local family="$1"
    DESTINATIONS_OUTPUT="$DESTINATIONS_OUTPUT" /usr/bin/python3 - "$family" <<'PY'
import os
import re
import sys

family = sys.argv[1]
for body in re.findall(r"\{([^{}]+)\}", os.environ.get("DESTINATIONS_OUTPUT", "")):
    fields = {}
    for entry in body.split(","):
        if ":" not in entry:
            continue
        key, value = entry.strip().split(":", 1)
        fields[key] = value
    identifier = fields.get("id", "")
    name = fields.get("name", "")
    if (
        fields.get("platform") == "iOS Simulator"
        and name.startswith(family)
        and re.fullmatch(r"[0-9A-Fa-f-]{36}", identifier)
    ):
        print(identifier)
        break
PY
}

matching_runtime_and_device_types() {
    /usr/bin/python3 - "$SIMULATOR_SDK_VERSION" <<'PY'
import json
import subprocess
import sys

sdk_version = sys.argv[1]
payload = json.loads(
    subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"])
)
for runtime in payload.get("runtimes", []):
    if runtime.get("isAvailable") is not True or runtime.get("version") != sdk_version:
        continue
    by_family = {
        item.get("productFamily"): item.get("identifier")
        for item in runtime.get("supportedDeviceTypes", [])
        if item.get("productFamily") in {"iPhone", "iPad"}
    }
    if by_family.get("iPhone") and by_family.get("iPad"):
        print(runtime["identifier"])
        print(by_family["iPhone"])
        print(by_family["iPad"])
    break
PY
}

create_missing_destinations() {
    local runtime_details runtime_id iphone_type ipad_type created_id
    runtime_details="$(matching_runtime_and_device_types)"
    [[ -n "$runtime_details" ]] || return 0

    runtime_id="$(printf '%s\n' "$runtime_details" | sed -n '1p')"
    iphone_type="$(printf '%s\n' "$runtime_details" | sed -n '2p')"
    ipad_type="$(printf '%s\n' "$runtime_details" | sed -n '3p')"

    if [[ -z "$IPHONE_DESTINATION_ID" ]]; then
        created_id="$(xcrun simctl create "Feresa Release iPhone $RUN_ID" "$iphone_type" "$runtime_id")"
        CREATED_DEVICE_IDS="$CREATED_DEVICE_IDS $created_id"
    fi
    if [[ -z "$IPAD_DESTINATION_ID" ]]; then
        created_id="$(xcrun simctl create "Feresa Release iPad $RUN_ID" "$ipad_type" "$runtime_id")"
        CREATED_DEVICE_IDS="$CREATED_DEVICE_IDS $created_id"
    fi
}

verify_xcresult_has_tests() {
    local label="$1"
    local result_bundle="$2"
    local summary_path="$RESULTS_ROOT/$label-summary.json"

    xcrun xcresulttool get test-results summary \
        --path "$result_bundle" \
        --compact > "$summary_path"

    /usr/bin/python3 - "$label" "$summary_path" <<'PY'
import json
import sys

label, summary_path = sys.argv[1:]
with open(summary_path, encoding="utf-8") as stream:
    summary = json.load(stream)

total = int(summary.get("totalTestCount", 0))
passed = int(summary.get("passedTests", 0))
failed = int(summary.get("failedTests", 0))
skipped = int(summary.get("skippedTests", 0))
result = summary.get("result")

if total <= 0:
    raise SystemExit(f"error: {label} XCTest produced zero tests; refusing a false pass")
if failed != 0 or result != "Passed":
    raise SystemExit(
        f"error: {label} XCTest result is {result!r}: "
        f"{passed} passed, {failed} failed, {skipped} skipped"
    )

print(
    f"{label} XCTest PASS: {total} total, "
    f"{passed} passed, {failed} failed, {skipped} skipped"
)
PY
}

run_xctest_matrix_entry() {
    local label="$1"
    local destination_id="$2"
    local result_bundle="$RESULTS_ROOT/$label.xcresult"

    xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme FeresaSlicer \
        -configuration Debug \
        -destination "platform=iOS Simulator,id=$destination_id" \
        -destination-timeout 120 \
        -derivedDataPath "$DERIVED_DATA_PATH" \
        -resultBundlePath "$result_bundle" \
        -parallel-testing-enabled NO \
        CODE_SIGNING_ALLOWED=NO \
        test

    verify_xcresult_has_tests "$label" "$result_bundle"
}

cd "$PROJECT_ROOT"
if [[ ! -f "$PROJECT_ROOT/ios/Frameworks/OrcaCore.xcframework/Info.plist" ||
      ! -f "$PROJECT_ROOT/ios/EngineResources/info/nozzle_info.json" ]]; then
    "$SCRIPT_DIR/orca-ios/prepare-core.sh"
fi
npm run test:viewer
npm run build:viewer
"$SCRIPT_DIR/generate-ios-project.sh"

SIMULATOR_SDK_VERSION="$(xcrun --sdk iphonesimulator --show-sdk-version)"
mkdir -p "$RESULTS_ROOT"

DESTINATIONS_OUTPUT="$(show_destinations)"
IPHONE_DESTINATION_ID="$(find_destination_id iPhone)"
IPAD_DESTINATION_ID="$(find_destination_id iPad)"

if [[ -z "$IPHONE_DESTINATION_ID" || -z "$IPAD_DESTINATION_ID" ]]; then
    create_missing_destinations
    DESTINATIONS_OUTPUT="$(show_destinations)"
    IPHONE_DESTINATION_ID="$(find_destination_id iPhone)"
    IPAD_DESTINATION_ID="$(find_destination_id iPad)"
fi

if [[ -n "$IPHONE_DESTINATION_ID" && -n "$IPAD_DESTINATION_ID" ]]; then
    run_xctest_matrix_entry iPhone "$IPHONE_DESTINATION_ID"
    run_xctest_matrix_entry iPad "$IPAD_DESTINATION_ID"
    printf '%s\n' "XCTest result bundles: $RESULTS_ROOT"
elif [[ -n "$IPHONE_DESTINATION_ID" || -n "$IPAD_DESTINATION_ID" ]]; then
    echo "error: incomplete Simulator matrix; both an iPhone and an iPad destination are required." >&2
    echo "$DESTINATIONS_OUTPUT" >&2
    exit 1
else
    printf '%s\n' \
        "COMPILE_ONLY: no XCTest ran because no Xcode-compatible iOS Simulator runtime is installed." \
        "Required Simulator SDK/runtime: iOS $SIMULATOR_SDK_VERSION." \
        "This result is NOT an iOS test pass and must not be used as a release approval." \
        > "$RESULTS_ROOT/COMPILE_ONLY.txt"
    cat "$RESULTS_ROOT/COMPILE_ONLY.txt" >&2
    xcodebuild \
        -project "$PROJECT_PATH" \
        -target FeresaSlicerTests \
        -target FeresaSlicerUITests \
        -configuration Debug \
        -sdk "iphonesimulator$SIMULATOR_SDK_VERSION" \
        CODE_SIGNING_ALLOWED=NO \
        ONLY_ACTIVE_ARCH=NO \
        EXCLUDED_SOURCE_FILE_NAMES=Assets.xcassets \
        ASSETCATALOG_COMPILER_APPICON_NAME= \
        build
    printf '%s\n' "Compile-only marker: $RESULTS_ROOT/COMPILE_ONLY.txt" >&2
fi
