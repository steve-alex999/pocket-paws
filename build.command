#!/bin/zsh
set -e
cd "$(dirname "$0")"
app="Pocket Paws.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Frames"
cp Info.plist "$app/Contents/"
cp Paws.icns Gaze.png Gaze.json "$app/Contents/Resources/"
cp Frames/*.png "$app/Contents/Resources/Frames/"
swiftc -O -module-cache-path .swift-cache PocketPaws.swift -o "$app/Contents/MacOS/PocketPaws"
xattr -d com.apple.FinderInfo "$app" 2>/dev/null || true
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep "$app"
"$app/Contents/MacOS/PocketPaws" --self-test
