#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
    Sources/Launcher/{Runtime,CompatibilityInstall}.swift Sources/Icons/*.swift \
    Sources/Bridge/Bridge.swift Sources/GeneratorCore/AppBinding.swift \
    Sources/Updates/{Release,StandaloneUpdate}.swift Tests/Shared/Engines/main.swift -o "$tmp/check"
"$tmp/check" "$PWD/dist/P11 Packager.app"
