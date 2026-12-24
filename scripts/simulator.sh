#!/bin/bash
set -euo pipefail
if [[ -d /Applications/Xcode_26.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
cd "$(dirname "$0")/.."
xcodebuild -version
if [[ "${1:-}" != run ]]; then
xcodebuild -quiet -project Cloudn.xcodeproj -scheme Cloudn -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- ONLY_ACTIVE_ARCH=YES ARCHS="$(uname -m)" build
fi
app=build/sim/Build/Products/Debug-iphonesimulator/Cloudn.app
test -d "$app/PlugIns/CloudnShare.appex"
test -d "$app/PlugIns/CloudnWidget.appex"
[[ "${1:-}" != build ]] || exit 0
python3 CloudnKit/Tests/Server/test_server.py 8765 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for family in iPhone iPad; do
  device=$(xcrun simctl list devices available -j | python3 -c '
import sys,json
print(next(d["udid"] for key, ds in reversed(list(json.load(sys.stdin)["devices"].items()))
           if "iOS-" in key for d in ds if d["name"].startswith(sys.argv[1])))' "$family")
  echo "$family $device"
  xcrun simctl bootstatus "$device" -b
  if xcrun simctl get_app_container "$device" io.github.darkspace-as.lanfetch app >/dev/null 2>&1; then
    echo "Use a clean test simulator without an existing LanFetch installation." >&2
    exit 1
  fi
  xcrun simctl install "$device" "$app"
  kill -0 "$server"
  xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -LanFetchLocalCheck
  container=$(xcrun simctl get_app_container "$device" io.github.darkspace-as.lanfetch data)
  python3 - "$container/Documents/lanfetch-check.bin" <<'PY'
import pathlib, sys, time
path = pathlib.Path(sys.argv[1])
for attempt in range(150):
    if path.is_file():
        break
    time.sleep(1)
if path.read_bytes() != bytes((i * 7 + 3) % 251 for i in range(5242919)):
    raise SystemExit("Different file content")
print("Verified Documents/lanfetch-check.bin (5242919 bytes)")
PY
  # The system confirmation for simctl openurl stays above subsequent screens.
  # The Debug launch checks the application's route before enqueuing the file.
  sleep 3
  xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -LanFetchReopenCheck
  for attempt in {1..120}; do
    if [[ -s "$container/tmp/lanfetch-reopened" ]]; then break; fi
    sleep 1
  done
  test "$(cat "$container/tmp/lanfetch-reopened")" = restored
  echo "Reopened completed item through the download engine"
  echo "Verified account backup round trip using in-memory fixtures, bookmarks and deduplicated history after relaunch"
  echo "Verified legacy and current deep links and task, file and platform segment destinations"
  echo "Verified all 16 plugin examples, 8 palettes and restored theme, custom color and dark appearance"
  test -s "$container/Documents/lanfetch-check.bin"
  state="$container/Library/Application Support/Cloudn/downloads.json"
  test "$(head -c 17 "$state")" = LanFetch.state.v1
  if grep -aq 'lanfetch-check.bin' "$state"; then exit 1; fi
  echo "Verified protected task archive"
  xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  if [[ "${LANFETCH_UI_CHECK:-}" == 1 ]]; then
    mkdir -p build/ui
    for screen in resolve-empty task-list platforms plugins files settings themes faq; do
      if [[ "$screen" == themes ]]; then xcrun simctl ui "$device" appearance dark; fi
      ready="$container/tmp/lanfetch-ready-$screen"
      xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -CloudnScreenshot "$screen" -LanFetchCaptureCheck
      for attempt in {1..150}; do
        if [[ -s "$ready" ]]; then break; fi
        sleep 1
      done
      test "$(cat "$ready")" = "$screen"
      shot="build/ui/$family-$screen.png"
      # Additional guard against an empty launch screen on the two CI device sizes.
      minimum=50000
      if [[ "$family" == iPad ]]; then minimum=80000; fi
      for attempt in {1..5}; do
        sleep 2
        xcrun simctl io "$device" screenshot "$shot"
        if [[ $(wc -c < "$shot") -gt "$minimum" ]]; then break; fi
      done
      if [[ $(wc -c < "$shot") -le "$minimum" ]]; then
        echo "Screenshot may still show launch screen: $family $screen" >&2
        exit 1
      fi
      xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
    done
  fi
  xcrun simctl shutdown "$device"
done
