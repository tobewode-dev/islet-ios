#!/bin/bash
set -euo pipefail
mkdir -p build/screens
xcrun simctl list runtimes
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
def priority(d):
    names=["iPhone 14", "iPhone 13", "iPhone 16e", "iPhone 15","iPhone 16", "iPhone 16 Pro"]
    return names.index(d["name"]) if d["name"] in names else 100
candidates=[item for k,items in devices.items() if "iOS-" in k and int(k.split("iOS-")[1].split("-")[0])>=17 for item in items if item["name"].startswith("iPhone")]
chosen=min(candidates,key=priority)
print(chosen["name"],file=sys.stderr)
print(chosen["udid"])
')
echo "$device"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO
xcrun simctl boot "$device"
trap 'xcrun simctl shutdown "$device" || true' EXIT
xcodebuild -project Islet.xcodeproj -scheme Islet -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$PWD/build/Simulator" \
    ONLY_ACTIVE_ARCH=YES build
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" build/Simulator/Build/Products/Debug-iphonesimulator/Islet.app
xcrun simctl status_bar "$device" override --time "9:41" --batteryState charged --batteryLevel 100 || true
for view in editor home shelf board calendar reader keyboard dark large quiet volume desk shelves drafts press; do
  echo "Rendering $view"
  if [[ "$view" = dark ]]; then xcrun simctl ui "$device" appearance dark; fi
  if [[ "$view" = large ]]; then
    xcrun simctl ui "$device" appearance light
    xcrun simctl ui "$device" content_size xxxLarge || xcrun simctl ui "$device" content_size xxx-large || true
  fi
  SIMCTL_CHILD_ISLET_SCREEN="$view" xcrun simctl launch --terminate-running-process "$device" dev.tobewode.islet \
      -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
  if [[ "$view" = editor ]]; then sleep 10; else sleep 4; fi
  xcrun simctl io "$device" screenshot "build/screens/$view.png"
  xcrun simctl terminate "$device" dev.tobewode.islet
done
