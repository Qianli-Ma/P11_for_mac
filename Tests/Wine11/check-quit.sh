#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
bin="${1:?Supply the absolute path to MetalSharp-Wine.app}/Contents/MacOS"
tmp=$(mktemp -d)
x86_64-w64-mingw32-gcc -Os -Wall -Werror -municode Engines/Shared/Display/Window.c -o "$tmp/Window.exe"
x86_64-w64-mingw32-gcc -Os -Wall -Werror Tests/Wine11/CheckQuit.c -o "$tmp/check.exe"
cd "$tmp"
export HOME="$tmp/home" WINEPREFIX="$tmp/prefix" WINEDEBUG=-all
mkdir "$HOME" "$WINEPREFIX"
cat > "$WINEPREFIX/user.reg" <<'REG'
WINE REGISTRY Version 2

[Software\\Wine\\Drivers]
"Graphics"="null"
REG
"$bin/wine" wineboot -i
"$bin/wine" "$tmp/check.exe"
"$bin/wine" wineboot --end-session --shutdown
"$bin/wineserver" -w
cd /
rm -rf "$tmp"
