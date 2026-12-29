#!/bin/bash
# Use a generated client, both original browsers, and the original 3.4 client entry.
set -euo pipefail
if [[ $# != 4 ]]; then
    echo "Usage: $0 client.app browser-3.4.0.2803.exe browser-3.5.0.4411.exe penglab-3.4.0.2803.exe" >&2
    exit 2
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(
    cd "$(dirname "$0")/../../.."
    xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$tmp/modules" \
        Sources/Launcher/{Runtime,CompatibilityInstall}.swift Sources/Icons/*.swift \
        Engines/Shared/Browser/{BrowserCompatibility,BrowserGraphics}.swift \
        Sources/GeneratorCore/AppBinding.swift Tests/Shared/Browser/main.swift -o "$tmp/check"
)
"$tmp/check" "$tmp" "$@"
