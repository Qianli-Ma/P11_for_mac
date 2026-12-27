#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=15.0
signing=(--force --sign "${P11_SIGN_IDENTITY:--}")
if [[ -n "${P11_SIGN_IDENTITY:-}" ]]; then
    signing+=(--options runtime --timestamp)
fi
mkdir -p build dist
if [[ ! -f build/shell32-10.0.dll || ! -f build/shell32-11.0.dll ||
      ! -f build/winemac-10.0.so || ! -f build/winemac-11.0.so ||
      scripts/client-menu.patch -nt build/winemac-10.0.so ||
      scripts/client-menu.patch -nt build/winemac-11.0.so ]]; then
    scripts/build-attachment-shell.sh
fi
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
cp Resources/Wine10.plist "$generator/Resources/"
for version in 10.0 11.0; do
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
tar -czf "$generator/Resources/ClientTemplate.tar.gz" --uid 0 --gid 0 --numeric-owner --no-mac-metadata --no-xattrs \
    -C "$client_template" Contents

codesign "${signing[@]}" "$app"
codesign --verify --deep --strict "$app"
destination="$PWD/dist/$name.app"
if [[ -d "$destination" ]]; then mv "$destination" "$stage/previous.app"; fi
mv "$app" "$destination"
echo "$destination"
