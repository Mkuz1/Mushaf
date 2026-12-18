#!/bin/zsh
# Builds Mushaf.app (release, ad-hoc signed) into ./build.
set -euo pipefail
cd "$(dirname "$0")"

# The macOS 27 Command Line Tools SDK expands @State through a macro plugin that ships only
# with Xcode; fall back to the 26.5 SDK when Xcode isn't selected.
if [[ "$(xcode-select -p)" == *CommandLineTools* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then
  export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi

# The Mac app's version: the VERSION file next to this script.
VERSION="$(tr -d '[:space:]' < VERSION)"
IFS=. read -r MAJOR MINOR PATCH <<< "$VERSION"
BUILD=$(( ${MAJOR:-0} * 10000 + ${MINOR:-0} * 100 + ${PATCH:-0} ))

swift build -c release
BIN="$(swift build -c release --show-bin-path)/MushafMac"
APP=build/Mushaf.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Mushaf"
# Amiri Quran (SIL OFL) for the ayah share cards, registered through ATSApplicationFontsPath.
mkdir -p "$APP/Contents/Resources/Fonts"
cp Assets/Fonts/AmiriQuran-Regular.ttf Assets/Fonts/OFL.txt "$APP/Contents/Resources/Fonts/"

# App icon: every size from Assets/AppIcon.png (rendered by scripts/make-icon.swift).
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Mushaf</string>
  <key>CFBundleDisplayName</key><string>Mushaf — Madinah Quran</string>
  <key>CFBundleIdentifier</key><string>com.mushaf.mac</string>
  <key>CFBundleExecutable</key><string>Mushaf</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.reference</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Record your recitation to compare it with the reciter. The recording stays on this Mac.</string>
  <key>CFBundleURLTypes</key>
  <array><dict>
    <key>CFBundleURLName</key><string>com.mushaf.mac</string>
    <key>CFBundleURLSchemes</key><array><string>mushaf</string></array>
  </dict></array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $PWD/$APP"
