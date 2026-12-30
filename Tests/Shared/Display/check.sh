#!/bin/bash
set -euo pipefail
if [[ $# != 1 ]]; then
    echo "Usage: $0 /path/to/running-export.app" >&2
    exit 2
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(
    cd "$(dirname "$0")/../../.."
    x86_64-w64-mingw32-gcc -Os -Wall -Werror Tests/Shared/Display/DocumentMonitor.c -o "$tmp/document.exe"
    xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
        Sources/Launcher/{Runtime,CompatibilityInstall}.swift Sources/Icons/*.swift \
        Sources/GeneratorCore/AppBinding.swift Engines/Shared/Display/ClientDisplay.swift \
        Tests/Shared/Display/main.swift -o "$tmp/check"
)
"$tmp/check" "$1" "$tmp/document.exe"
