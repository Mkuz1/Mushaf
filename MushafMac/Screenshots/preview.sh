#!/bin/zsh
# Review shots of features before release (not App Store screenshots): the reader zoomed in, the sync sheet and
# the subject colours, in English and Arabic, into ../../build/preview/. Uses the real app (build/Mushaf.app, from make-app.sh).
# Zoom comes from mushaf://zoom/<scale>; sheets are separate windows, so the sync shots take the whole screen.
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
screen() { screencapture -x "$OUT/$1.png" && echo "$1.png"; }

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
  link "mushaf://zoom/1.6"; grab "$lang-2-zoom-1.6x"
  link "mushaf://zoom/2.5"; grab "$lang-3-zoom-2.5x"
  link "mushaf://zoom/1"
  link "mushaf://sync"; screen "$lang-4-sync-off"
  quit
  # Sync on (with a made-up code; the status line shows whatever the server answers from this branch).
  defaults write $ID syncCode "acid acorn acre acts afar affix"
  launch
  link "mushaf://sync"; screen "$lang-5-sync-on"
  quit
  # Subject colours, with their titles above the pages; the next page shows they change with it.
  # Without sync (the test code's mailbox holds another device's settings, language included).
  for k in syncCode syncBase syncLocal syncLast; do defaults delete $ID $k 2>/dev/null; done
  defaults write $ID language "$lang"
  defaults write $ID subjects -bool true
  launch
  link "mushaf://surah/18"; grab "$lang-6-subjects"
  link "mushaf://page/300"; grab "$lang-7-subjects-page-300"
  quit
  defaults write $ID theme Night
  launch
  link "mushaf://page/50"; grab "$lang-8-subjects-night"
  defaults write $ID theme Coloured
done
quit
ls -la "$OUT"
