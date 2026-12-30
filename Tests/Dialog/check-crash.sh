#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
    Sources/Launcher/{Runtime,CompatibilityInstall,ClientCrash,ClientAbout}.swift Sources/Icons/*.swift \
    Sources/Updates/{Release,StandaloneUpdate}.swift Tests/Dialog/CheckCrash.swift -o "$tmp/check"

check() {
    local app="$tmp/$1.app"
    mkdir -p "$app/Contents/Resources"
    cp "Engines/$2/Config.plist" "$app/Contents/Resources/Settings.plist"
    local info="$app/Contents/Info.plist"
    cp Resources/Info.plist "$info"
    plutil -replace CFBundleIdentifier -string "org.p11.client.$1" "$info"
    plutil -replace CFBundleShortVersionString -string 1.2.5 "$info"
    plutil -replace CFBundleVersion -string 21 "$info"
    "$tmp/check" "$app" "$3" "$4"
}

check portable.wine10 Wine10 10.0 独立安装版
check exported10 Wine10 10.0 自行打包版
IFS=. read -r major minor patch <<< "$(sw_vers -productVersion)"
if ((major > 26 || (major == 26 && minor >= 4))); then
    check portable.wine11 Wine11 11.0 独立安装版
    check exported11 Wine11 11.0 自行打包版
fi
if ((major >= 27)); then
    check portable.wine17 Wine17 17.0 独立安装版
    check exported17 Wine17 17.0 自行打包版
fi
