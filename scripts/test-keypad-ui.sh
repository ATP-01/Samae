#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Test production Passcode Theme UI in a simulator host without native access.
set -euo pipefail
keypad_repo=$(cd "$(dirname "$0")/.." && pwd)
keypad_results="${KEYPAD_UI_RESULT_DIR:-${RUNNER_TEMP:-$keypad_repo/build}/facet-keypad-ui-results}"
mkdir -p "$keypad_results"
keypad_results=$(cd "$keypad_results" && pwd)
if [[ -e "$keypad_results/ImportTests.xcresult" ]]; then
    echo "Refusing to overwrite an existing ImportTests.xcresult; choose a fresh KEYPAD_UI_RESULT_DIR." >&2
    exit 2
fi
exec > >(tee "$keypad_results/run.log") 2>&1
keypad_work=$(mktemp -d)
keypad_simulator=""

cleanup() {
    keypad_status=$?
    set +e
    trap - EXIT
    if [[ -d "$keypad_results/ImportTests.xcresult" ]]; then
        xcrun xcresulttool export attachments --path "$keypad_results/ImportTests.xcresult" \
            --output-path "$keypad_results/screenshots" > "$keypad_results/attachment-export.log" 2>&1 || \
            echo "PNG export failed; screenshots remain in ImportTests.xcresult. See attachment-export.log."
        xcrun xcresulttool get test-results summary --path "$keypad_results/ImportTests.xcresult" \
            > "$keypad_results/xcresult-summary.json" 2> "$keypad_results/summary-export.log" || true
    fi
    python3 - "$keypad_results" "$keypad_status" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
lines = ["Facet production-component simulator UI harness", "Exit status: " + sys.argv[2],
         "Native access: unavailable; no hotd0g transport is linked.",
         "Scope: actual Apple Files taps, cancellation/reopen, PASSTHM/ZIP import, malformed archives, automatic inspection and failure/retry.",
         "Language: English Passcode Theme under English and Vietnamese launch locales; no Wallpaper option.",
         "Appearance: light/dark screenshots of enabled top-right toolbar Apply after automatic in-memory inspection and import.",
         "Placement: Apply belongs to the navigation bar; Restore is the last Form action at the bottom.",
         "Operation feedback: Apply/Restore success offers optional Refresh SpringBoard or Later; failed writes offer no refresh.",
         "Apply/Restore tests use opt-in in-memory writes and app-container backups. Refresh is a counted callback, not NeoSpring.",
         "The default fixture writer rejects writes. These tests do not verify device access, device writes or an actual respring.",
         "Not covered: full-app startup/navigation, physical device writes, iCloud or third-party file providers.",
         "Fixtures: synthetic color PNGs only; no uploaded user artwork.",
         "Harness Info exposes only its Documents fixture folder for Files navigation.", ""]
for name in ("build.log", "test.log"):
    path = root / name
    if path.exists():
        matches = [line for line in path.read_text(errors="replace").splitlines()
                   if any(token in line for token in ("Test Suite", "Test Case", "Executed", "error:", "** TEST", "** BUILD"))]
        lines.extend([name + ":"] + matches[-100:] + [""])
(root / "summary.txt").write_text("\n".join(lines) + "\n")
PY
    if [[ -n "$keypad_simulator" ]]; then
        xcrun simctl shutdown "$keypad_simulator" >/dev/null 2>&1 || true
        xcrun simctl delete "$keypad_simulator" >/dev/null 2>&1 || true
    fi
    rm -rf "$keypad_work"
    echo "UI harness results: $keypad_results"
    exit "$keypad_status"
}
trap cleanup EXIT

if [[ "$(uname -s)" != Darwin ]] || ! xcrun --find simctl >/dev/null 2>&1 || \
   ! xcrun --sdk iphonesimulator --show-sdk-path >/dev/null 2>&1; then
    echo "BLOCKED: macOS, full Xcode and the iOS Simulator SDK are required."
    exit 2
fi
if ! command -v xcodegen >/dev/null 2>&1; then
    echo "BLOCKED: XcodeGen is required. Install it with brew install xcodegen."
    exit 2
fi
xcrun simctl list -j > "$keypad_work/simulators.json"
keypad_choice=$(python3 - "$keypad_work/simulators.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and ".iOS-" in r["identifier"]]
if not runtimes:
    print("BLOCKED: No available iOS Simulator runtime.", file=sys.stderr)
    sys.exit(2)
runtime = max(runtimes, key=lambda r: tuple(map(int, r["version"].split("."))))
parts = list(map(int, runtime["version"].split("."))) + [0, 0]
version = (parts[0] << 16) | (parts[1] << 8) | parts[2]
devices = [d for d in data["devicetypes"] if d["name"].startswith("iPhone")
           and d.get("minRuntimeVersion", 0) <= version <= d.get("maxRuntimeVersion", 0xFFFFFFFF)]
if not devices:
    print("BLOCKED: No compatible iPhone Simulator device type.", file=sys.stderr)
    sys.exit(2)
preferred = next((d for d in devices if d["name"] == "iPhone 16 Pro"), devices[-1])
print(runtime["identifier"] + "\t" + preferred["identifier"])
PY
)
IFS=$'\t' read -r keypad_runtime keypad_device_type <<< "$keypad_choice"
keypad_project="$keypad_work/project"
mkdir -p "$keypad_project/Harness" "$keypad_project/UITests"
keypad_sources=(Sources/App/Brand.swift Sources/App/FacetLog.swift
    Sources/App/LockScreenTool.swift Sources/App/TemporaryExport.swift
    Sources/Core/LockScreenDesign.swift Sources/Core/PasscodeThemeErrorText.swift
    Sources/Core/KeypadThemeImportSession.swift Sources/Core/KeypadThemeStore.swift)
for source in "${keypad_sources[@]}"; do
    mkdir -p "$keypad_project/$(dirname "$source")"
    cp "$keypad_repo/$source" "$keypad_project/$source"
    cmp "$keypad_repo/$source" "$keypad_project/$source"
done
cp -R "$keypad_repo/Sources/Assets.xcassets" "$keypad_project/Sources/"
for keypad_strings in "$keypad_repo"/Sources/Resources/*.lproj/Localizable.strings; do
    test -f "$keypad_strings" || continue
    keypad_language_directory=$(basename "$(dirname "$keypad_strings")")
    mkdir -p "$keypad_project/Sources/Resources/$keypad_language_directory"
    cp "$keypad_strings" "$keypad_project/Sources/Resources/$keypad_language_directory/Localizable.strings"
done
cp "$keypad_repo/Tests/UITests/KeypadUIHarnessApp.swift" "$keypad_project/Harness/"
cp "$keypad_repo/Tests/UITests/KeypadImportUITests.swift" "$keypad_project/UITests/"
cp "$keypad_repo/Tests/UITests/KeypadUIHarness.yml" "$keypad_project/project.yml"
python3 - "$keypad_repo" "$keypad_project" "$keypad_results" "${keypad_sources[@]}" <<'PY'
from pathlib import Path
import hashlib, json, plistlib, re, sys
repo, project, result = map(Path, sys.argv[1:4])
# Keep review screenshots on the same version/build as the real app, without
# adding a YAML dependency or changing any production build configuration.
production_spec = (repo / "project.yml").read_text()
harness_spec = (project / "project.yml").read_text()
versions = {}
for setting in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
    pattern = r"(?m)^\s*" + re.escape(setting) + r":\s*[\"']?([0-9]+(?:\.[0-9]+)*)[\"']?\s*$"
    values = re.findall(pattern, production_spec)
    if len(values) != 1:
        raise SystemExit("Expected one numeric production " + setting)
    versions[setting] = values[0]
    harness_spec, replacements = re.subn(
        r"(?m)^(\s*" + re.escape(setting) + r":)\s*[^\r\n]*$",
        lambda match: match.group(1) + " " + json.dumps(values[0]), harness_spec)
    if replacements != 1:
        raise SystemExit("Expected one harness " + setting)
(project / "project.yml").write_text(harness_spec)
print("UI harness production version: " + versions["MARKETING_VERSION"] + " (" + versions["CURRENT_PROJECT_VERSION"] + ")")
info = plistlib.loads((repo / "Info.plist").read_bytes())
info["CFBundleDisplayName"] = "Facet UI Harness"
info["UIFileSharingEnabled"] = True
info["LSSupportsOpeningDocumentsInPlace"] = True
(project / "Info.plist").write_bytes(plistlib.dumps(info))
hashes = {name: hashlib.sha256((repo / name).read_bytes()).hexdigest() for name in sys.argv[4:]}
(result / "production-source-sha256.json").write_text(json.dumps(hashes, indent=2) + "\n")
PY
xcodegen generate --spec "$keypad_project/project.yml"
mkdir -p "$keypad_project/KeypadUIHarness.xcodeproj/project.xcworkspace/xcshareddata/swiftpm"
cp "$keypad_repo/Facet.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" \
   "$keypad_project/KeypadUIHarness.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
keypad_simulator=$(xcrun simctl create "Facet Keypad UI $$" "$keypad_device_type" "$keypad_runtime")
echo "Disposable simulator: $keypad_runtime / $keypad_device_type"
xcrun simctl boot "$keypad_simulator"
xcrun simctl bootstatus "$keypad_simulator" -b
keypad_args=(-project "$keypad_project/KeypadUIHarness.xcodeproj" -scheme KeypadUIHarness -configuration Debug
    -destination "platform=iOS Simulator,id=$keypad_simulator" -derivedDataPath "$keypad_work/DerivedData"
    -parallel-testing-enabled NO -disableAutomaticPackageResolution
    CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=-)
set +e
xcodebuild "${keypad_args[@]}" build-for-testing 2>&1 | tee "$keypad_results/build.log"
keypad_build_status=${PIPESTATUS[0]}
set -e
if [[ "$keypad_build_status" -ne 0 ]]; then exit "$keypad_build_status"; fi
xcrun simctl install "$keypad_simulator" "$keypad_work/DerivedData/Build/Products/Debug-iphonesimulator/KeypadUIHarness.app"
keypad_container=$(xcrun simctl get_app_container "$keypad_simulator" com.huami.facet.keypad-ui-harness data)
test -d "$keypad_container"
python3 "$keypad_repo/Tests/UITests/seed-keypad-fixtures.py" "$keypad_container/Documents"
set +e
xcodebuild "${keypad_args[@]}" -only-testing:KeypadImportUITests \
    -resultBundlePath "$keypad_results/ImportTests.xcresult" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 120 \
    -maximum-test-execution-time-allowance 180 test-without-building 2>&1 | tee "$keypad_results/test.log"
keypad_test_status=${PIPESTATUS[0]}
set -e
exit "$keypad_test_status"
