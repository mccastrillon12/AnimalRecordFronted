#!/bin/bash
set -euo pipefail
mkdir -p ipad-store
xcrun simctl list devices available | grep iPad || true
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=[d for k,v in json.load(sys.stdin)["devices"].items() if "iOS" in k for d in v if "iPad Pro" in d["name"] and ("13-inch" in d["name"] or "12.9-inch" in d["name"])]
print(devices[-1]["udid"] if devices else "")')
if [[ -z "$device" ]]; then
  model=$(xcrun simctl list devicetypes | awk '/iPad Pro/ && /13-inch|12.9-inch/{v=$NF} END{gsub(/[()]/,"",v);print v}')
  device=$(xcrun simctl create 'Animal Record iPad' "$model")
fi
xcrun simctl boot "$device" || true
xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 || true
app=build/sim/Build/Products/Debug-iphonesimulator/Runner.app
if [[ ! -d "$app" ]]; then
  app=$(find build -type d -name Runner.app -path '*iphonesimulator*' -print -quit)
fi
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
xcrun simctl install "$device" "$app"
data=$(xcrun simctl get_app_container "$device" "$bundle" data)
SIMCTL_CHILD_STORE_FIXTURE=yes xcrun simctl launch --stdout=/tmp/ipad-out --stderr=/tmp/ipad-err "$device" "$bundle" -AppleLanguages '(es)' -AppleLocale es_CO
for page in inicio animales agenda detalle perfil; do
  for i in {1..65}; do
    [[ -f "$data/Documents/$page.ready" || -f "$data/Documents/finished" ]] && break
    sleep 1
  done
  [[ -f "$data/Documents/finished" ]] && break
  if [[ ! -f "$data/Documents/$page.ready" ]]; then
    xcrun simctl io "$device" screenshot ipad-store/diagnostic.png
    grep -Ei 'error|exception|failed|STORE:' /tmp/ipad-{out,err} | tail -35 || true
    exit 1
  fi
  xcrun simctl io "$device" screenshot "ipad-store/$page.png"
  sips -g pixelWidth -g pixelHeight "ipad-store/$page.png"
  touch "$data/Documents/$page.done"
done
