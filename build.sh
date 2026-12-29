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
for input in Native/Camera/* scripts/{build-camera.sh,camera-17.patch}; do
    if [[ ! -f "$camera/aarch64-unix/avicap32.so" || ! -f "$camera/aarch64-unix/qcap.so" ||
          ! -x "$camera/aarch64-unix/P11Camera" ||
          ! -f "$camera/aarch64-windows/qcap.dll" || ! -f "$camera/i386-windows/qcap.dll" ||
          "$input" -nt "$camera/aarch64-unix/qcap.so" ]]; then
        scripts/build-attachment-shell.sh
        break
    fi
done
if [[ ! -f build/P11EndSession.exe || ! -f build/dnsapi.so ||
      scripts/build-wine17.sh -nt build/P11EndSession.exe || scripts/build-wine17.sh -nt build/dnsapi.so ||
      Native/ClientExit.c -nt build/P11EndSession.exe || scripts/shutdown-17.patch -nt build/P11EndSession.exe ||
      scripts/libresolv-17.patch -nt build/dnsapi.so ]]; then
    scripts/build-attachment-shell.sh
fi
for version in "${versions[@]}"; do
    if [[ ! -f build/shell32-$version.dll || ! -f build/winemac-$version.so ||
          scripts/attachment-open.patch -nt build/shell32-$version.dll ||
          scripts/client-menu.patch -nt build/winemac-$version.so ||
          ($version == 10.0 && scripts/display-10.patch -nt build/winemac-$version.so) ]]; then
        scripts/build-attachment-shell.sh
        break
    fi
done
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
    -o "$client/MacOS/P11"
"${swiftc[@]}" Native/Picker/main.swift -o "$picker/Contents/MacOS/macpicker"
"${swiftc[@]}" Sources/Updates/Release.swift Native/Relaunch/main.swift -o "$generator/Helpers/relaunch"
# Only Wine 17 clients launch this helper. The 4 KB spawn API needs macOS 26.
xcrun clang -arch arm64 -mmacosx-version-min=26.0 -Os -Wall -Wextra -Werror Native/Wine4K.c -o "$generator/Helpers/Wine4K"
codesign "${signing[@]}" "$generator/Helpers/Wine4K"
x86_64-w64-mingw32-gcc -Os -s -municode Native/Window.c -o "$res/Window.exe"
x86_64-w64-mingw32-gcc -Os -s -shared Native/Picker/macfiledlg.{c,def} -o "$res/macfiledlg.dll" -lole32 -luser32 -luuid
# GNU ld derives a DLL's preferred image base from the output name. Keep the
# random staging directory out of that name so unchanged releases match on disk.
compat_source="$PWD/Native/PenglabBrowserCompat.c"
quit_source="$PWD/Native/WindowQuit.c"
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
cp LICENSE Resources/Settings.plist "$res"
cp Resources/{Wine10,Wine11}.plist "$generator/Resources/"
cp build/{P11EndSession.exe,dnsapi.so} "$generator/Resources/"
codesign "${signing[@]}" "$generator/Resources/dnsapi.so"
cp -R "$camera" "$generator/Resources/"
codesign "${signing[@]}" --entitlements Native/P11Camera.entitlements "$generator/Resources/camera-17/aarch64-unix/P11Camera"
for module in avicap32 qcap; do
    codesign "${signing[@]}" "$generator/Resources/camera-17/aarch64-unix/$module.so"
done
for version in "${versions[@]}"; do
    cp "build/shell32-$version.dll" "$generator/Resources/"
    cp "build/winemac-$version.so" "$generator/Resources/"
    codesign "${signing[@]}" "$generator/Resources/winemac-$version.so"
done
cp LICENSE Resources/{Settings.plist,UpdatePublicKey.txt} scripts/{copy-wine-layout,install-client-menu} "$generator/Resources/"
# Wine's registry import expects a Windows UTF-16LE byte-order mark.
{ printf '\377\376'; iconv -f UTF-8 -t UTF-16LE Resources/Display.reg; } > "$res/Display.reg"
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
