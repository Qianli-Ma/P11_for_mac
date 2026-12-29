#!/bin/bash
set -euo pipefail

fail() { echo "$*" >&2; exit 1; }
[[ $# == 3 ]] || fail "用法：$0 OLD_SIGNED.app OUTPUT_DIR UPDATE_PRIVATE_KEY"
[[ -n "${P11_SIGN_IDENTITY:-}" && "$P11_SIGN_IDENTITY" != - ]] || fail "请设置 Developer ID 签名身份 P11_SIGN_IDENTITY。"
old=$(cd "$1" && pwd -P)
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
key=$3
project=$(cd "$(dirname "$0")/.." && pwd -P)
packager="$project/dist/P11 Packager.app"
source="$packager/Contents"
codesign --verify --deep --strict "$packager"

info="$old/Contents/Info.plist"
id=$(plutil -extract CFBundleIdentifier raw "$info")
case "$id" in
    org.p11.client.portable.wine10) wine=10 ;;
    org.p11.client.portable.wine11) wine=11 ;;
    org.p11.client.portable.wine17) wine=17 ;;
    *) fail "原应用不是可更新的独立安装版。" ;;
esac
signer='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13] and certificate leaf[subject.OU] = "GGM8M63XBU"'
requirement="$signer and identifier \"$id\""
codesign --verify --deep --strict -R="$requirement" "$old"
resources="$old/Contents/Resources"
[[ -f "$resources/PengLab.tar" ]] || fail "原应用缺少客户端归档。"
[[ "$(plutil -extract WineVersion raw "$resources/Settings.plist")" == "$wine.0" ]] || fail "Wine 版本与应用标识不符。"
hash=$(plutil -extract WineCDHash raw "$resources/Settings.plist")
codesign --verify --deep --strict -R="cdhash H\"$hash\"" "$resources/Engine/MetalSharp-Wine.app"

previous=$(plutil -extract CFBundleVersion raw "$info")
build=$(plutil -extract CFBundleVersion raw "$source/Info.plist")
version=$(plutil -extract CFBundleShortVersionString raw "$source/Info.plist")
[[ "$previous" =~ ^[1-9][0-9]*$ && "$build" =~ ^[1-9][0-9]*$ && "$build" -gt "$previous" ]] ||
    fail "构建号必须是递增的正整数（$previous → $build）。"
archive="P11-Menu-Wine$wine-b$build.zip"
for file in "鹏实 e.app" "$archive" "$archive.sig"; do
    [[ ! -e "$out/$file" && ! -L "$out/$file" ]] || fail "目标已存在：$out/$file"
done

stage=$(mktemp -d "$out/.standalone.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/鹏实 e.app"
cp -cR "$old" "$app"
tar -xzf "$source/Resources/ClientTemplate.tar.gz" -C "$app" Contents/MacOS/P11
cp "$source/Helpers/relaunch" "$app/Contents/Helpers/relaunch"
cp "$source/Resources/UpdatePublicKey.txt" "$app/Contents/Resources/UpdatePublicKey.txt"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$build" "$app/Contents/Info.plist"
/bin/sh "$source/Resources/install-client-menu" "$resources/Engine/MetalSharp-Wine.app" "$app"
signing=(--force --sign "$P11_SIGN_IDENTITY" --options runtime --timestamp)
for binary in Contents/Helpers/relaunch Contents/Resources/Wine/lib/wine/aarch64-unix/winemac.so; do
    codesign "${signing[@]}" "$app/$binary"
    codesign --verify --strict -R="$signer" "$app/$binary"
done
codesign "${signing[@]}" "$app"
codesign --verify --deep --strict -R="$requirement" "$app"

# Ship only the launcher and menu drivers. Keep the full engine and Windows payload local.
(
    cd "$app"
    zip -q -9 -MM "$stage/$archive" Contents/Info.plist Contents/MacOS/P11 Contents/Helpers/relaunch \
        Contents/Resources/UpdatePublicKey.txt Contents/_CodeSignature/CodeResources \
        Contents/Resources/Wine/lib/wine/aarch64-unix/winemac.so \
        Contents/Resources/Wine/lib/wine/aarch64-windows/winemac.drv \
        Contents/Resources/Wine/lib/wine/i386-windows/winemac.drv
)
xcrun swift -module-cache-path "$project/build/modules" "$project/scripts/update-sign.swift" sign \
    "$key" "$stage/$archive" "$app/Contents/Resources/UpdatePublicKey.txt"
mv "$app" "$stage/$archive" "$stage/$archive.sig" "$out/"
printf '%s\n' "$out/鹏实 e.app" "$out/$archive" "$out/$archive.sig"
