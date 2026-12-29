#!/bin/bash
# Start an exported Wine 10 client on the built-in screen. Connect a display
# to its left without restarting the client, then pass the running .app here.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 running-client.app" >&2; exit 2; }
resources="$1/Contents/Resources"
settings="$resources/Settings.plist"
binding="$resources/ClientBinding.plist"
[[ $(plutil -extract WineVersion raw "$settings") == 10.0 ]]
cache=$(plutil -extract cachePath raw "$binding")
prefix="$(plutil -extract dataPath raw "$binding")/prefix"
hash=$(plutil -extract WineSHA256 raw "$settings")
wine="$cache/Wine/10.0-$hash/MetalSharp-Wine.app/Contents/MacOS/wine"
if ! ps -axww -o comm= | grep -Fx "$prefix/drive_c/Program Files (x86)/penglab/penglab.exe" >/dev/null; then
    echo "The client must still be running in the original session." >&2
    exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
x86_64-w64-mingw32-gcc -Wall -Werror -O2 "$(dirname "$0")/Bounds.c" -o "$tmp/bounds.exe" -luser32
swift - <<'SWIFT' | LC_ALL=C sort > "$tmp/mac"
import AppKit
let screens = NSScreen.screens
guard screens.contains(where: { $0.frame.minX < 0 }) else {
    fputs("Place a second screen left of the primary display.\n", stderr)
    exit(1)
}
for screen in screens {
    let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! NSNumber).uint32Value
    let rect = CGDisplayBounds(id)
    // P11 uses Wine's 192 DPI desktop coordinates for all monitors.
    print(CGDisplayIsMain(id), Int(2 * rect.minX), Int(2 * rect.minY), Int(2 * rect.maxX), Int(2 * rect.maxY))
}
SWIFT
WINEPREFIX="$prefix" WINEDEBUG=-all "$wine" "$tmp/bounds.exe" | tr -d '\r' | LC_ALL=C sort > "$tmp/wine"
diff -u "$tmp/mac" "$tmp/wine"
echo "PASS Wine 10 monitor bounds match the Mac desktop at 192 DPI"
