#!/bin/zsh
# Draws the khatmah widget in a booted simulator (widget-shots.swift) into <out dir>.
#   widget-shots.sh <simulator udid> <out dir>
set -euo pipefail
HERE="${0:A:h}"; W="$HERE/../flutter_app/ios/KhatmahWidget"; mkdir -p "$2"
xcrun -sdk iphonesimulator swiftc -parse-as-library -D WIDGET_SHOTS -target "$(uname -m)-apple-ios17.0-simulator" \
  "$W/KhatmahPlan.swift" "$W/KhatmahWidget.swift" "$HERE/widget-shots.swift" -o "$2/widget-shots"
xcrun simctl spawn "$1" "${2:A}/widget-shots" "${2:A}"
rm "$2/widget-shots"
