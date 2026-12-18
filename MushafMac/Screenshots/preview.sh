#!/bin/zsh
# Review shots of features before release (not App Store screenshots): memorisation and the name of Allah in
# black, in English and Arabic, into ../../build/preview/. Uses the real app (build/Mushaf.app, from make-app.sh).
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
  # Memorisation: the name of Allah in red, then in black; the words hidden with the verse numbers kept,
  # some revealed, the first word as a hint; mistakes marked; the surahs and khatmah screen.
  link "mushaf://page/50"; grab "$lang-1-allah-red"
  quit
  defaults write $ID allahBlack -bool true
  launch
  link "mushaf://page/50"; grab "$lang-2-allah-black"
  link "mushaf://memorise/hide"; grab "$lang-3-hidden"
  link "mushaf://memorise/reveal/9"; grab "$lang-4-revealed"
  link "mushaf://memorise/hint"; grab "$lang-5-hint"
  link "mushaf://memorise/show"
  link "mushaf://memorise/mistake/3/14/3"; link "mushaf://memorise/mistake/3/15/5"; grab "$lang-6-mistakes"
  link "mushaf://memorise/screen"; screen "$lang-7-memorise-screen"
done
quit
ls -la "$OUT"
