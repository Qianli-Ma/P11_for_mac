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
check_app() {
    codesign --verify --deep --strict "$1"
    diff -rq "$2/Contents" "$1/Contents"
}
check_app "$tmp/image/P11 Packager.app" "${1:-P11 Packager.app}"
check_app "$tmp/unpacked/P11 Packager.app" "P11 Packager.app"
