#!/bin/bash
# Optional arguments are verified MetalSharp-Wine.app paths, in 17/10/11 order.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun clang -O2 -Wall -Werror -fobjc-arc -framework Foundation -framework AVFoundation \
    -framework CoreVideo -framework CoreMedia -framework Accelerate Tests/Camera/FrameCheck.m -o "$tmp/check"
"$tmp/check"
if [[ $# == 0 ]]; then
    echo "No local engines supplied. Skipping exported app checks."
    exit 0
fi
[[ $# == 3 ]] || { echo "Supply all three engines in Wine 17, 10, 11 order." >&2; exit 2; }
source="dist/P11 Packager.app/Contents/Resources"
for ver in 17 10 11; do
    app="$tmp/$ver.app"
    mkdir -p "$app/Contents/Resources" "$app/Contents/Helpers"
    cp Resources/Info.plist "$app/Contents/"
    settings=Wine$ver
    if [[ $ver == 17 ]]; then settings=Settings; fi
    cp "Resources/$settings.plist" "$app/Contents/Resources/Settings.plist"
    /bin/sh "$source/copy-wine-layout" "$1" "$app"
    lib="$app/Contents/Resources/Wine/lib/wine"
    info="$app/Contents/Info.plist"
    if [[ $ver == 17 ]]; then
        test -x "$app/Contents/Helpers/Wine4K"
        codesign --verify --strict "$app/Contents/Helpers/Wine4K"
        cmp "$source/P11EndSession.exe" "$app/Contents/Resources/P11EndSession.exe"
        cmp "$source/dnsapi.so" "$lib/aarch64-unix/dnsapi.so"
        cmp "$1/Contents/lib/wine/aarch64-windows/dnsapi.dll" "$lib/aarch64-windows/dnsapi.dll"
    else
        test ! -e "$app/Contents/Helpers/Wine4K"
        test ! -e "$app/Contents/Resources/P11EndSession.exe"
        test ! -e "$lib/aarch64-unix/dnsapi.so"
    fi
    usage=$(plutil -extract NSCameraUsageDescription raw "$info")
    test -n "$usage"
    if ! microphone=$(plutil -extract NSMicrophoneUsageDescription raw -expect string "$info") ||
       [[ $microphone != *语音* || $microphone != *视频* || $microphone != *通话* ]]; then
        echo "FAIL Wine $ver client needs a microphone purpose for voice and video calls" >&2
        exit 1
    fi
    for module in qcap.so avicap32.so P11Camera; do
        test -x "$lib/aarch64-unix/$module"
        codesign --verify --strict "$lib/aarch64-unix/$module"
        cmp "$lib/aarch64-unix/$module" "$source/camera-17/aarch64-unix/$module"
    done
    for arch in aarch64-windows i386-windows; do
        cmp "$1/Contents/lib/wine/$arch/avicap32.dll" "$lib/$arch/avicap32.dll"
        cmp "$source/camera-17/$arch/qcap.dll" "$lib/$arch/qcap.dll"
    done
    cmp "$source/camera-17/COPYING.LIB" "$app/Contents/Resources/Wine/COPYING.LIB"
    echo "PASS Wine $ver client layout"
    shift
done
