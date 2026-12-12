#!/bin/zsh
# Generates MushafVision.xcodeproj (Apple Vision Pro) with XcodeGen, and its layered app icon from the Mac icon.
# MUSHAF_BUILD: the build number (default 1). The version is the Mac app's (MushafMac/VERSION).
set -euo pipefail
cd "$(dirname "$0")"
export MUSHAF_VERSION="$(tr -d '[:space:]' < ../MushafMac/VERSION)"
export MUSHAF_BUILD="${MUSHAF_BUILD:-1}"
swiftc -O make-assets.swift -o "${TMPDIR:-/tmp}/make-vision-assets"
"${TMPDIR:-/tmp}/make-vision-assets" ../MushafMac/Assets/AppIcon.png Assets.xcassets
xcodegen generate --spec project.yml
echo "MushafVision.xcodeproj: $MUSHAF_VERSION ($MUSHAF_BUILD)"
