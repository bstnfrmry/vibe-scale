#!/bin/bash
# Tests the logic and reading the scale, then saving to Apple Health in a simulator of its own.
set -euo pipefail
cd "$(dirname "$0")/.."
(cd Core && swift test -c release -Xswiftc -enable-testing 2>&1 | grep -E "Test run|error|✘|One frame")
phone=$(xcrun simctl create "Vibe Scale test" "iPhone 17")
trap 'xcrun simctl shutdown $phone 2>/dev/null || true; xcrun simctl delete $phone' EXIT
xcrun simctl boot "$phone"
xcrun simctl bootstatus "$phone" >/dev/null
xcodegen -q
rm -rf build/test.xcresult
xcodebuild test -quiet -project VibeScale.xcodeproj -scheme VibeScale -derivedDataPath build -only-testing:VibeScaleUITests/HealthTests \
  -resultBundlePath build/test.xcresult -destination "platform=iOS Simulator,id=$phone"
echo PASS
