#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
xcrun --sdk macosx swiftc Sources/Model.swift Tests/main.swift -o build/checks
build/checks
xcodebuild -project Islet.xcodeproj -scheme Islet -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build
app=build/DerivedData/Build/Products/Release-iphoneos/Islet.app
test -x "$app/Islet"
xcrun lipo -verify_arch arm64 "$app/Islet"
plutil -lint "$app/Info.plist"
rm -rf build/Payload
mkdir -p build/Payload
ditto "$app" build/Payload/Islet.app
cd build
rm -f Islet-unsigned.ipa
/usr/bin/zip -qr9 Islet-unsigned.ipa Payload
/usr/bin/unzip -tq Islet-unsigned.ipa
shasum -a 256 Islet-unsigned.ipa
