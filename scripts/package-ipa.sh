#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Build an iPhone/iPad device package. No signing or publication.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -d /Applications/Xcode_26.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
xcodebuild -version
mkdir -p build
stage=$(mktemp -d "$PWD/build/device-package.XXXXXX")
xcodebuild -quiet -project Cloudn.xcodeproj -scheme Cloudn \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build/device" CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
app="$stage/Payload/Cloudn.app"
mkdir -p "$stage/Payload"
ditto "$PWD/build/device/Build/Products/Release-iphoneos/Cloudn.app" "$app"
for bundle in "$app" "$app/PlugIns/CloudnShare.appex" "$app/PlugIns/CloudnWidget.appex"; do
  plist="$bundle/Info.plist"
  plutil -lint "$plist"
  executable=$(plutil -extract CFBundleExecutable raw -o - "$plist")
  test -x "$bundle/$executable"
  test "$(plutil -extract DTPlatformName raw -o - "$plist")" = iphoneos
  test ! -e "$bundle/embedded.mobileprovision"
  xcrun lipo "$bundle/$executable" -verify_arch arm64
  xcrun vtool -show-build "$bundle/$executable"
  plutil -extract CFBundleIdentifier raw -o - "$plist"
done
for rule in CloudnKit/Sources/CloudnKit/Plugins/Sources/*; do
  cmp "$rule" "$app/CloudnKit_CloudnKit.bundle/Sources/$(basename "$rule")"
  if [[ "$rule" == *.wdplugin ]]; then cmp "$rule" "Examples/$(basename "$rule")"; fi
done
cmp CloudnKit/Sources/CloudnKit/Plugins/Sources/official.json docs/examples/official.json
for rule in CloudnKit/Sources/CloudnKit/Plugins/Builtins/*.json; do
  cmp "$rule" "$app/CloudnKit_CloudnKit.bundle/Builtins/$(basename "$rule")"
done
result="$PWD/build/LanFetch-unsigned.ipa"
(cd "$stage" && ditto -c -k --norsrc --keepParent Payload "$result")
unzip -tq "$result"
shasum -a 256 "$result"
recipient=${IPA_RECIPIENT:-}
if [[ -n "$recipient" ]]; then
  ssl=openssl
  if [[ -x /opt/homebrew/opt/openssl@3/bin/openssl ]]; then
    ssl=/opt/homebrew/opt/openssl@3/bin/openssl
  elif [[ -x /usr/local/opt/openssl@3/bin/openssl ]]; then
    ssl=/usr/local/opt/openssl@3/bin/openssl
  fi
  printf '%s' "$recipient" | "$ssl" base64 -d -A > "$stage/recipient.der"
  "$ssl" x509 -inform DER -in "$stage/recipient.der" -out "$stage/recipient.pem"
  "$ssl" smime -encrypt -binary -aes256 -in "$result" -outform DER \
    -out "$result.p7m" "$stage/recipient.pem"
  test -s "$result.p7m"
fi
