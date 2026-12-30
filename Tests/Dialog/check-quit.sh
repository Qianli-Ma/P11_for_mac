#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
    Sources/Launcher/{Runtime,CompatibilityInstall,ClientQuit}.swift Sources/Icons/*.swift \
    Sources/Bridge/Bridge.swift Sources/GeneratorCore/AppBinding.swift \
    Sources/Updates/{Release,StandaloneUpdate}.swift Tests/Dialog/CheckQuit.swift -o "$tmp/check"
bundle="$tmp/Packager.app/Contents"
mkdir -p "$bundle/Resources"
cp Resources/Info.plist "$bundle/"
cp Engines/Wine17/Config.plist "$bundle/Resources/Settings.plist"
cp Engines/Wine11/Config.plist "$bundle/Resources/Wine11.plist"
cp Engines/Wine10/Config.plist "$bundle/Resources/Wine10.plist"
"$tmp/check" "$tmp/Packager.app"
