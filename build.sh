#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=15.0
signing=(--force --sign "${P11_SIGN_IDENTITY:--}")
if [[ -n "${P11_SIGN_IDENTITY:-}" ]]; then
    signing+=(--options runtime --timestamp)
fi
mkdir -p build dist
versions=(10.0 11.0 17.0)
camera=build/camera-17

# All engines are built together. Keep patch selection in the engine recipes.
wine_components_current() {
    local version input output
    local -a inputs outputs
    inputs=(scripts/build-attachment-shell.sh Engines/Shared/{Attachments,Menu}/*.patch
            Engines/Wine*/build.sh Engines/Wine*/Patches/*.patch
            Engines/Shared/Camera/* Engines/Wine17/Camera/* Engines/Wine17/ClientExit.c)
    outputs=(build/P11EndSession.exe build/dnsapi.so "$camera/COPYING.LIB"
             "$camera"/aarch64-unix/{avicap32.so,qcap.so,P11Camera}
             "$camera"/{aarch64,i386}-windows/qcap.dll)
    for version in "${versions[@]}"; do
        outputs+=("build/shell32-$version.dll" "build/winemac-$version.so")
    done
    [[ -x "$camera/aarch64-unix/P11Camera" ]] || return 1
    for output in "${outputs[@]}"; do
        [[ -f "$output" ]] || return 1
        for input in "${inputs[@]}"; do
            if [[ ! -f "$input" || "$input" -nt "$output" ]]; then return 1; fi
        done
    done
    return 0
}
wine_components_current || scripts/build-attachment-shell.sh

stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
name=$(plutil -extract CFBundleName raw Resources/Info.plist)
app="$stage/$name.app"
generator="$app/Contents"
client_template="$stage/ClientTemplate.app"
client="$client_template/Contents"
res="$client/Resources"
picker="$client/Helpers/macpicker.app"
mkdir -p "$generator"/{MacOS,Resources,Helpers} "$client/MacOS" "$picker/Contents/MacOS" "$res"
swiftc=(xcrun swiftc -O -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules")

"${swiftc[@]}" Sources/GeneratorUI/*.swift Sources/GeneratorCore/*.swift \
    Sources/Launcher/{Runtime,CompatibilityInstall}.swift Sources/Icons/*.swift Sources/Updates/{Release,StandaloneUpdate}.swift \
    -o "$generator/MacOS/$name"
"${swiftc[@]}" Sources/{Launcher,Icons,Updates,Bridge}/*.swift Sources/GeneratorCore/AppBinding.swift \
    Engines/Shared/{Browser,Display,Network}/*.swift \
    -o "$client/MacOS/P11"
"${swiftc[@]}" Native/Picker/main.swift -o "$picker/Contents/MacOS/macpicker"
"${swiftc[@]}" Sources/Updates/Release.swift Native/Relaunch/main.swift -o "$generator/Helpers/relaunch"
# Only Wine 17 clients launch this helper. The 4 KB spawn API needs macOS 26.
xcrun clang -arch arm64 -mmacosx-version-min=26.0 -Os -Wall -Wextra -Werror Engines/Wine17/Wine4K.c -o "$generator/Helpers/Wine4K"
codesign "${signing[@]}" "$generator/Helpers/Wine4K"
x86_64-w64-mingw32-gcc -Os -s -municode Engines/Shared/Display/Window.c -o "$res/Window.exe"
x86_64-w64-mingw32-gcc -Os -s -shared Native/Picker/macfiledlg.{c,def} -o "$res/macfiledlg.dll" -lole32 -luser32 -luuid
# GNU ld derives a DLL's preferred image base from the output name. Keep the
# random staging directory out of that name so unchanged releases match on disk.
compat_source="$PWD/Engines/Shared/Browser/PenglabBrowserCompat.c"
quit_source="$PWD/Engines/Shared/Display/WindowQuit.c"
(
    cd "$res"
    x86_64-w64-mingw32-gcc -Os -s -shared -Wl,--no-insert-timestamp "$compat_source" -o PenglabBrowserCompat.dll
    x86_64-w64-mingw32-gcc -Os -s -shared -Wl,--no-insert-timestamp "$quit_source" -o WindowQuit.dll
)

cp Resources/Info.plist "$generator"
cp Resources/Info.plist "$client"
plutil -replace CFBundleExecutable -string P11 "$client/Info.plist"
plutil -replace CFBundleName -string "鹏实 e" "$client/Info.plist"
plutil -replace CFBundleDisplayName -string "鹏实 e" "$client/Info.plist"
plutil -insert NSDockTilePlugIn -string P11Dock.docktileplugin "$client/Info.plist"
cp Native/Picker/Info.plist "$picker/Contents"
# WineEngine.settingsName and existing clients depend on these bundle names.
cp LICENSE "$res"
cp Engines/Wine17/Config.plist "$res/Settings.plist"
cp "$res/Settings.plist" "$generator/Resources/"
cp Engines/Wine10/Config.plist "$generator/Resources/Wine10.plist"
cp Engines/Wine11/Config.plist "$generator/Resources/Wine11.plist"
cp build/{P11EndSession.exe,dnsapi.so} "$generator/Resources/"
codesign "${signing[@]}" "$generator/Resources/dnsapi.so"
cp -R "$camera" "$generator/Resources/"
codesign "${signing[@]}" --entitlements Engines/Shared/Camera/P11Camera.entitlements "$generator/Resources/camera-17/aarch64-unix/P11Camera"
for module in avicap32 qcap; do
    codesign "${signing[@]}" "$generator/Resources/camera-17/aarch64-unix/$module.so"
done
for version in "${versions[@]}"; do
    cp "build/shell32-$version.dll" "$generator/Resources/"
    cp "build/winemac-$version.so" "$generator/Resources/"
    codesign "${signing[@]}" "$generator/Resources/winemac-$version.so"
done
cp LICENSE Resources/UpdatePublicKey.txt scripts/copy-wine-layout Engines/Shared/Menu/install-client-menu "$generator/Resources/"
# Wine's registry import expects a Windows UTF-16LE byte-order mark.
{ printf '\377\376'; iconv -f UTF-8 -t UTF-16LE Engines/Shared/Display/Display.reg; } > "$res/Display.reg"
cp "$res/Display.reg" "$generator/Resources/"
scripts/build-icon.sh "$res/Generic.icns"
cp "$res/Generic.icns" "$generator/Resources/"
scripts/build-dock-plugin.sh "$client_template"
codesign "${signing[@]}" "$picker"
if [[ -n "${P11_SIGN_IDENTITY:-}" ]]; then
    codesign "${signing[@]}" "$client/PlugIns/P11Dock.docktileplugin"
    codesign "${signing[@]}" "$generator/Helpers/relaunch"
fi
codesign "${signing[@]}" "$client_template"
codesign --verify --deep --strict "$client_template"
/usr/bin/tar -czf "$generator/Resources/ClientTemplate.tar.gz" --uid 0 --gid 0 --numeric-owner --no-mac-metadata --no-xattrs \
    -C "$client_template" Contents

codesign "${signing[@]}" "$app"
codesign --verify --deep --strict "$app"
destination="$PWD/dist/$name.app"
if [[ -d "$destination" ]]; then mv "$destination" "$stage/previous.app"; fi
mv "$app" "$destination"
echo "$destination"
