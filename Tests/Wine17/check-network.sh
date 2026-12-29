#!/bin/bash
# Pass an absolute path to the Wine 17 MetalSharp-Wine.app.
set -euo pipefail
cd "$(dirname "$0")/../.."
bin="${1:?Supply the path to MetalSharp-Wine.app}/Contents/MacOS"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
x86_64-w64-mingw32-gcc -Os -s -municode Engines/Shared/Display/Window.c -o "$tmp/Window.exe"
x86_64-w64-mingw32-gcc -Os -Wall -Werror Tests/Wine17/CheckNetwork.c -o "$tmp/check.exe" -lwinhttp
cd "$tmp"
export HOME="$tmp/home" WINEPREFIX="$tmp/prefix" WINEDEBUG=-all
mkdir "$HOME" "$WINEPREFIX"
cat > "$WINEPREFIX/user.reg" <<'REG'
WINE REGISTRY Version 2

[Software\\Wine\\Drivers]
"Graphics"="null"
REG
"$bin/wine" wineboot -i
touch "$WINEPREFIX/drive_c/p11-network-test"
status=0
"$bin/wine" "$tmp/check.exe" || status=$?
"$bin/wine" wineboot --end-session --shutdown
"$bin/wineserver" -w
exit "$status"
