#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$tmp/image" || return 1; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
xcrun swiftc -module-cache-path "$PWD/build/modules" Sources/GeneratorUI/InstallPrompt.swift Tests/Install/main.swift -o "$tmp/test"
"$tmp/test"
cd dist
shasum -a 256 -c P11-Packager-macOS-arm64.{dmg,zip}.sha256
ditto -xk P11-Packager-macOS-arm64.zip "$tmp/unpacked"
mkdir "$tmp/image"
hdiutil attach -readonly -nobrowse -mountpoint "$tmp/image" P11-Packager-macOS-arm64.dmg
mounted=true
test "$(readlink "$tmp/image/Applications")" = /Applications
for folder in image unpacked; do
    app="$tmp/$folder/P11 Packager.app"
    codesign --verify --deep --strict "$app"
    diff -rq "P11 Packager.app/Contents" "$app/Contents"
done
