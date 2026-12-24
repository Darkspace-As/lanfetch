#!/bin/bash
set -euo pipefail
if [[ -d /Applications/Xcode_26.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
cd "$(dirname "$0")/.."
xcodebuild -version
xcodebuild -quiet -project Cloudn.xcodeproj -scheme Cloudn -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO build
app=build/sim/Build/Products/Debug-iphonesimulator/Cloudn.app
test -d "$app/PlugIns/CloudnShare.appex"
test -d "$app/PlugIns/CloudnWidget.appex"
for family in iPhone iPad; do
  device=$(xcrun simctl list devices available -j | python3 -c '
import sys,json
print(next(d["udid"] for key, ds in reversed(list(json.load(sys.stdin)["devices"].items()))
           if "iOS-" in key for d in ds if d["name"].startswith(sys.argv[1])))' "$family")
  echo "$family $device"
  xcrun simctl bootstatus "$device" -b
  xcrun simctl install "$device" "$app"
  xcrun simctl launch "$device" io.github.darkspace-as.lanfetch
  sleep 6
  xcrun simctl openurl "$device" lanfetch://downloads
  sleep 3
  xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  xcrun simctl shutdown "$device"
done
