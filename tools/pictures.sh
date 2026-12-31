#!/bin/bash
# Runs the app with made-up weights in a simulator of its own, and leaves the pictures in build/pictures.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=$(xcrun simctl create "Vibe Scale demo" "iPhone 17")
trap 'xcrun simctl shutdown $phone 2>/dev/null || true; xcrun simctl delete $phone' EXIT
xcrun simctl boot "$phone"
xcrun simctl bootstatus "$phone" >/dev/null
sleep 25   # a new iPhone greets you with a notification
xcrun simctl status_bar "$phone" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4
xcodegen -q
rm -rf build/demo.xcresult build/pictures
code=0
xcodebuild test -quiet -project VibeScale.xcodeproj -scheme VibeScale -derivedDataPath build -resultBundlePath build/demo.xcresult \
  -only-testing:VibeScaleUITests/DemoTests -destination "platform=iOS Simulator,id=$phone" || code=$?
xcrun xcresulttool export attachments --path build/demo.xcresult --output-path build/pictures >/dev/null
/usr/bin/python3 - <<'PY'
import json, os, re
d = "build/pictures/"
for t in json.load(open(d + "manifest.json")):
    for a in t["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}", "", a["suggestedHumanReadableName"])
        os.rename(d + a["exportedFileName"], d + name)
PY
exit $code
