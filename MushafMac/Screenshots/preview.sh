#!/bin/zsh
# Review shots of features before release (not App Store screenshots): the reader zoomed in, and the sync sheet,
# in English and Arabic, into ../../build/preview/. Uses the real app (build/Mushaf.app, from make-app.sh).
# Zooming is done through the Navigate menu with System Events; where UI scripting isn't allowed, those shots
# are missing and the rest still come out.
set -uo pipefail
cd "$(dirname "$0")"
APP=../build/Mushaf.app
OUT=../../build/preview
ID=com.mushaf.mac
mkdir -p "$OUT"
swiftc -O window-id.swift -o "$TMPDIR/window-id"

quit() { osascript -e 'quit app "Mushaf"' 2>/dev/null; pkill -x Mushaf 2>/dev/null; sleep 3; }
launch() { open "$APP"; sleep 30; }
link() { open "$1"; sleep 15; }
grab() {
  local id; id=$("$TMPDIR/window-id") || { screencapture -x "$OUT/debug-$1.png"; return; }
  screencapture -x -o -l"$id" "$OUT/$1.png" && echo "$1.png"
}
menu() {  # menu <menu> <item>
  osascript -e "tell application \"System Events\" to tell process \"Mushaf\" to click menu item \"$2\" of menu \"$1\" of menu bar 1" \
    || echo "could not use the $1 menu"
  sleep 3
}

for lang in en ar; do
  quit
  defaults delete $ID 2>/dev/null
  defaults write $ID language "$lang"
  defaults write $ID pagesChoiceMade -bool true
  defaults write $ID kahfAsked -bool true
  defaults write $ID kahfReminder -bool false
  defaults write $ID dualPage -bool true
  defaults write $ID theme Coloured
  defaults write $ID lastUpdateCheck -float "$(date +%s)"
  launch
  link "mushaf://surah/18"; grab "$lang-1-reader"
  if [ $lang = en ]; then nav=Navigate; zin="Zoom In"; else nav="التنقل"; zin="تكبير"; fi
  menu "$nav" "$zin"; grab "$lang-2-zoom-1.5x"
  menu "$nav" "$zin"; grab "$lang-3-zoom-2.25x"
  link "mushaf://sync"; grab "$lang-4-sync-off"
  if [ $lang = en ]; then start="Start Sync"; else start="ابدأ المزامنة"; fi
  osascript -e "tell application \"System Events\" to tell process \"Mushaf\" to click button \"$start\" of sheet 1 of window 1" \
    || echo "could not press $start"
  sleep 8; grab "$lang-5-sync-on"
done
quit
ls -la "$OUT"
