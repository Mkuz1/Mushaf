#!/bin/zsh
# Apple Vision Pro App Store screenshots from the app in the visionOS simulator (a Debug build: its -screen launch
# argument), in English, French and Arabic, into ../ios-assets/appstore-assets/vision/<lang>/, at the App Store's
# 3840 x 2160.
set -uo pipefail
cd "$(dirname "$0")"
APP="$1"   # the simulator build's Mushaf.app
OUT=../ios-assets/appstore-assets/vision
ID=com.kousa.mushaf
limit() { local t=$1; shift; perl -e 'alarm shift; exec @ARGV' "$t" "$@"; }
# An Apple Vision Pro simulator on the newest visionOS runtime installed (made if there is none).
UDID=$(xcrun simctl list -j devices available | python3 -c '
import json, sys, re
best = None
for runtime, items in json.load(sys.stdin)["devices"].items():
    m = re.search(r"(?:xrOS|visionOS)-(\d+)-(\d+)", runtime)
    if not m: continue
    for d in items:
        if "Vision" in d["name"]:
            key = (int(m.group(1)), int(m.group(2)))
            if best is None or key > best[0]: best = (key, d["udid"])
print(best[1] if best else "")')
if [ -z "$UDID" ]; then
  RUNTIME=$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.(xrOS|visionOS)-[0-9-]+' | tail -1)
  TYPE=$(xcrun simctl list devicetypes | grep -i "vision" | grep -oE 'com\.apple\.CoreSimulator\.SimDeviceType\.[A-Za-z0-9.-]+' | tail -1)
  UDID=$(xcrun simctl create "Apple Vision Pro" "$TYPE" "$RUNTIME") || { xcrun simctl list; exit 1; }
fi
echo "Simulator: $UDID"
xcrun simctl boot "$UDID" || exit 1
xcrun simctl bootstatus "$UDID" -b || exit 1
open -a Simulator --args -CurrentDeviceUDID "$UDID" 2>/dev/null
sleep 30
xcrun simctl install "$UDID" "$APP" || exit 1

# The simulator's view, scaled to 2160 high and cropped or padded (Mushaf's dark green) to 3840 x 2160.
fit() {
  sips --resampleHeight 2160 "$1" >/dev/null
  local w; w=$(sips -g pixelWidth "$1" | awk '/pixelWidth/{print $2}')
  if [ "$w" -ge 3840 ]; then sips --cropToHeightWidth 2160 3840 "$1" >/dev/null
  else sips --padToHeightWidth 2160 3840 --padColor 031C14 "$1" >/dev/null; fi
}

shot() {  # shot <file> <wait> <launch arguments...>
  local file=$1 wait=$2; shift 2
  
# Checks of memorisation, not for the App Store: the name of Allah in red and in black, the words hidden (verse
# numbers kept), some revealed, the first word as a hint, the other verses dimmed while one is recited, the
# memorisation screen and the settings.
for lang in en ar; do
  m=(-language $lang -tvHelpSeen YES -dualPage YES -tvTheme Coloured -page 50)
  shot "$CHECK/$lang-m1-allah-red.png" 35 "${m[@]}" -screen reader
  shot "$CHECK/$lang-m2-allah-black.png" 35 "${m[@]}" -screen reader -allahBlack YES
  shot "$CHECK/$lang-m3-hidden.png" 35 "${m[@]}" -screen reader -allahBlack YES -memo/hide YES
  shot "$CHECK/$lang-m4-revealed.png" 40 "${m[@]}" -screen reader -memo/hide YES -reveal 9
  shot "$CHECK/$lang-m5-hint.png" 40 "${m[@]}" -screen reader -memo/hide YES -memo/hint YES -reveal 3
  shot "$CHECK/$lang-m6-dim.png" 40 "${m[@]}" -screen recite -memo/dim YES
  shot "$CHECK/$lang-m7-mistakes.png" 35 "${m[@]}" -screen reader -memo/mistakes '("3:14:3","3:15:5")'
  shot "$CHECK/$lang-m8-memorise.png" 30 "${m[@]}" -screen memorise
  shot "$CHECK/$lang-m9-settings.png" 30 "${m[@]}" -screen settings
done
limit 30 xcrun simctl terminate "$UDID" $ID 2>/dev/null
  limit 60 xcrun simctl launch "$UDID" $ID "$@" >/dev/null || return
  sleep "$wait"
  limit 60 xcrun simctl io "$UDID" screenshot "$file" >/dev/null && echo "$file $(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/{printf "%s ", $2}')" && fit "$file"
}

if [ "${PREVIEW:-}" != 1 ]; then
for lang in en fr ar; do
  mkdir -p "$OUT/$lang"
  rm -f "$OUT/$lang"/*.png
  common=(-language $lang -tvHelpSeen YES -dualPage YES)
  shot "$OUT/$lang/01.png" 35 "${common[@]}" -screen reader -page 2 -tvTheme Coloured
  shot "$OUT/$lang/02.png" 40 "${common[@]}" -screen recite -page 50 -tvTheme Coloured
  shot "$OUT/$lang/03.png" 35 "${common[@]}" -screen text -page 1 -tvTheme Coloured
  shot "$OUT/$lang/04.png" 35 "${common[@]}" -screen panel -page 2 -tvTheme Coloured
  shot "$OUT/$lang/05.png" 35 "${common[@]}" -screen reader -page 293 -tvTheme Night
  shot "$OUT/$lang/06.png" 25 -language $lang -tvHelpSeen NO -screen help -tvTheme Coloured
  shot "$OUT/$lang/07.png" 20 -language $lang -tvHelpSeen YES -screen dedication -page 1
done
fi
# Checks, not for the App Store: the settings and recitation screens open as from their buttons.
CHECK=check
mkdir -p "$CHECK"
for lang in en ar; do
  for screen in settings recitation; do
    shot "$CHECK/$lang-$screen.png" 30 -language $lang -tvHelpSeen YES -screen $screen -page 2 -tvTheme Coloured
  done
  # Subject colours with their titles above the pages, on two spreads and at night.
  shot "$CHECK/$lang-subjects-293.png" 35 -language $lang -tvHelpSeen YES -dualPage YES -subjects YES -screen reader -page 293 -tvTheme Coloured
  shot "$CHECK/$lang-subjects-300.png" 35 -language $lang -tvHelpSeen YES -dualPage YES -subjects YES -screen reader -page 300 -tvTheme Coloured
  shot "$CHECK/$lang-subjects-night.png" 35 -language $lang -tvHelpSeen YES -dualPage YES -subjects YES -screen reader -page 50 -tvTheme Night
done

# Checks of memorisation, not for the App Store: the name of Allah in red and in black, the words hidden (verse
# numbers kept), some revealed, the first word as a hint, the other verses dimmed while one is recited, the
# memorisation screen and the settings.
for lang in en ar; do
  m=(-language $lang -tvHelpSeen YES -dualPage YES -tvTheme Coloured -page 50)
  shot "$CHECK/$lang-m1-allah-red.png" 35 "${m[@]}" -screen reader
  shot "$CHECK/$lang-m2-allah-black.png" 35 "${m[@]}" -screen reader -allahBlack YES
  shot "$CHECK/$lang-m3-hidden.png" 35 "${m[@]}" -screen reader -allahBlack YES -memo/hide YES
  shot "$CHECK/$lang-m4-revealed.png" 40 "${m[@]}" -screen reader -memo/hide YES -reveal 9
  shot "$CHECK/$lang-m5-hint.png" 40 "${m[@]}" -screen reader -memo/hide YES -memo/hint YES -reveal 3
  shot "$CHECK/$lang-m6-dim.png" 40 "${m[@]}" -screen recite -memo/dim YES
  shot "$CHECK/$lang-m7-mistakes.png" 35 "${m[@]}" -screen reader -memo/mistakes '("3:14:3","3:15:5")'
  shot "$CHECK/$lang-m8-memorise.png" 30 "${m[@]}" -screen memorise
  shot "$CHECK/$lang-m9-settings.png" 30 "${m[@]}" -screen settings
done
limit 30 xcrun simctl terminate "$UDID" $ID 2>/dev/null
