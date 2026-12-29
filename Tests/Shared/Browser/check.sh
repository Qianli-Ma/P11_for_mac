#!/bin/bash
# Pass a generated application and the two unmodified WeChatAppEx.exe files.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 client.app browser-3.4.0.2803.exe browser-3.5.0.4411.exe" >&2
    exit 2
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(
    cd "$(dirname "$0")/../../.."
    xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$tmp/modules" \
        Sources/Launcher/{Runtime,CompatibilityInstall}.swift Sources/Icons/*.swift \
        Engines/Shared/Browser/BrowserCompatibility.swift Tests/Shared/Browser/main.swift -o "$tmp/check"
)
"$tmp/check" "$tmp" "$@"
