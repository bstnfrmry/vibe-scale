#!/bin/bash
# Builds the app and installs it on your iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=${PHONE:-$(xcrun devicectl list devices | awk '/iPhone/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F-]{36}$/) { print $i; exit } }')}
[ -n "$phone" ] || { echo "No iPhone found."; exit 1; }
xcodegen -q
# Release: reading a frame takes far longer in a debug build.
xcodebuild -quiet -project VibeScale.xcodeproj -scheme VibeScale -configuration Release -derivedDataPath build \
  -destination generic/platform=iOS -allowProvisioningUpdates build
for try in $(seq 360); do
  xcrun devicectl list devices | grep "$phone" | grep -qv unavailable && break
  [ "$try" = 1 ] && echo "Can't see your iPhone. Plug it in, or put it on the same Wi-Fi as this Mac."
  [ "$try" = 360 ] && exit 1
  sleep 5
done
xcrun devicectl device install app --device "$phone" build/Build/Products/Release-iphoneos/VibeScale.app
echo "Installed."
