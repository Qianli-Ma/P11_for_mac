#!/bin/bash
# For the launcher check, use a 3.4.0.2803 export on macOS without automatic proxy configuration.
set -euo pipefail
cd "$(dirname "$0")/../../.."
if [[ $# != 1 && $# != 2 ]]; then
    echo "Usage: $0 /path/to/MetalSharp-Wine.app [/path/to/exported-client.app]" >&2
    exit 2
fi
bin="${1:?Supply the path to MetalSharp-Wine.app}/Contents/MacOS"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
x86_64-w64-mingw32-gcc -Os -s -municode Engines/Shared/Display/Window.c -o "$tmp/Window.exe"
x86_64-w64-mingw32-gcc -Os -Wall -Werror Tests/Shared/Network/CheckNetwork.c -o "$tmp/check.exe" -lwinhttp
if [[ $# == 2 ]]; then
    xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
        Sources/Launcher/{Runtime,CompatibilityInstall}.swift Engines/Shared/Network/NetworkCompatibility.swift \
        Sources/Bridge/Bridge.swift Sources/GeneratorCore/AppBinding.swift Sources/Icons/*.swift \
        Tests/Shared/Network/CheckClientNetwork.swift -o "$tmp/client-check"
fi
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
if [[ $status == 0 && $# == 2 ]]; then
    "$tmp/client-check" "$2" "$tmp" "$bin/wine" && "$bin/wine" "$tmp/check.exe" --after-launcher || status=$?
fi
"$bin/wine" wineboot --end-session --shutdown
"$bin/wineserver" -w
exit "$status"
