#!/bin/sh
set -eu
src=$(dirname "$0")/../Sources/Dock
dest="$1/Contents/PlugIns/P11Dock.docktileplugin"
mkdir -p "$dest/Contents/MacOS"
cp "$src/Info.plist" "$dest/Contents/Info.plist"
xcrun clang -arch arm64 -mmacosx-version-min=15.0 -Os -fobjc-arc -framework AppKit -bundle \
    "$src/DockPlugin.m" -o "$dest/Contents/MacOS/P11Dock"
codesign --force --sign - "$dest"
