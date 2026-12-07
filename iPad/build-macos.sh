#!/bin/bash
set -euo pipefail

# Build the bundled iPad client without signing. Xcode resolves the committed
# Swift package lock file. To run on hardware, use Xcode with your own team.
here="$(cd "$(dirname "$0")" && pwd)"
destination="${1:-$PWD/LinkDesk-iPad-build}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
command -v xcodebuild >/dev/null || { echo "需要安装 Xcode 的 Mac。" >&2; exit 1; }
project="$here/client/Moonlight.xcodeproj"
for test_source in "$here"/client/tests/ld_*_test.c; do
    test_bin="$destination/$(basename "$test_source" .c)"
    cc -std=c11 -Wall -Wextra -Werror "$test_source" -o "$test_bin"
    "$test_bin"
done
args=(-project "$project" -scheme Moonlight -onlyUsePackageVersionsFromResolvedFile
      -derivedDataPath "$destination/DerivedData" CODE_SIGNING_ALLOWED=NO)
xcodebuild "${args[@]}" -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild "${args[@]}" -configuration Release -destination 'generic/platform=iOS' build
products="$destination/DerivedData/Build/Products"
device_app="$products/Release-iphoneos/Moonlight.app"
platform=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "$device_app/Info.plist")
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$device_app/Info.plist")
[[ "$platform" == "iPhoneOS" && -x "$device_app/$executable" ]]
staging=$(mktemp -d)
simulator=""
cleanup() {
    if [[ -n "$simulator" ]]; then xcrun simctl delete "$simulator" || true; fi
    rm -rf "$staging"
}
trap cleanup EXIT
mkdir "$staging/Payload"
ditto "$device_app" "$staging/Payload/Moonlight.app"
(cd "$staging" && ditto -c -k --keepParent Payload "$destination/LinkDesk-iPad-unsigned.ipa")
if [[ "${LINKDESK_SIMULATOR_TEST:-0}" == 1 ]]; then
    xcrun simctl list devices available --json > "$staging/devices.json"
    python3 - "$staging/devices.json" > "$staging/selection" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))["devices"]
pairs = [(runtime, device) for runtime, group in devices.items() if ".iOS-" in runtime
         for device in group if device.get("isAvailable") and device.get("deviceTypeIdentifier")
         and ".iPad-" in device["deviceTypeIdentifier"]]
if not pairs:
    sys.exit("Xcode 没有可用的 iPad 模拟器，请先安装 iOS 模拟器运行时并创建一个 iPad 模拟器。")
def priority(pair):
    runtime, device = pair
    kind = device["deviceTypeIdentifier"]
    return ("iPad-Air-5th-generation" in kind, ".iPad-Air" in kind,
            tuple(map(int, runtime.split(".iOS-")[-1].split("-"))))
runtime, device = max(pairs, key=priority)
print(device["deviceTypeIdentifier"])
print(runtime)
PY
    device_type=$(sed -n '1p' "$staging/selection")
    runtime=$(sed -n '2p' "$staging/selection")
    echo "模拟器设备和系统 $device_type $runtime"
    simulator=$(xcrun simctl create "LinkDesk-$$" "$device_type" "$runtime")
    xcrun simctl boot "$simulator"
    xcrun simctl bootstatus "$simulator" -b
    sim_app="$products/Debug-iphonesimulator/Moonlight.app"
    xcrun simctl install "$simulator" "$sim_app"
    bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$sim_app/Info.plist")
    launch=$(xcrun simctl launch "$simulator" "$bundle")
    pid=${launch##*: }
    [[ "$pid" =~ ^[0-9]+$ ]]
    sleep 5
    xcrun simctl spawn "$simulator" launchctl list > "$staging/processes"
    awk -v pid="$pid" '$1 == pid {found=1} END {exit !found}' "$staging/processes"
    xcrun simctl io "$simulator" screenshot "$destination/iPad-start.png"
    xcrun simctl terminate "$simulator" "$bundle"
    xcrun simctl launch "$simulator" "$bundle" -LDSessionControlsSmoke
    docs="$(xcrun simctl get_app_container "$simulator" "$bundle" data)/Documents"
    for ((attempt=0; attempt<45; attempt++)); do
        [[ -f "$docs/ld-session-test.txt" ]] && break
        sleep 1
    done
    cat "$docs/ld-session-test.txt"
    [[ "$(cat "$docs/ld-session-test.txt")" == PASS ]]
    cp "$docs"/iPad-{session,shortcuts,keyboard}.png "$destination/"
fi
echo "Xcode 工程位于 $project"
echo "未签名设备包位于 $destination/LinkDesk-iPad-unsigned.ipa"

