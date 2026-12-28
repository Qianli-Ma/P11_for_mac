#!/bin/bash
set -euo pipefail

if [[ $# -gt 1 ]]; then
    echo "用法：./package.sh [发行私钥路径]" >&2
    exit 2
fi
key=${1-}
if [[ $# -eq 1 ]]; then
    [[ "$key" = /* ]] || key="$PWD/$key"
fi

cd "$(dirname "$0")"
mkdir -p dist
# Keep the lock descriptor open until the build and attachment replacement finish.
exec 9<>dist/.package.lock
if ! lockf -s -t 0 9; then
    echo "无法锁定此检出的打包目录。请等当前打包完成后重试。" >&2
    exit 1
fi
zip=P11-Packager-macOS-arm64.zip
dmg=P11-Packager-macOS-arm64.dmg
app="dist/$(plutil -extract CFBundleName raw Resources/Info.plist).app"
stage=$(mktemp -d "$PWD/dist/.package.XXXXXX")
trap 'rm -rf "$stage"' EXIT

./build.sh
ditto -c -k --norsrc --keepParent "$app" "$stage/$zip"
if [[ $# -eq 1 ]]; then
    xcrun swift -module-cache-path "$PWD/build/modules" scripts/update-sign.swift sign \
        "$key" "$stage/$zip" "$app/Contents/Resources/UpdatePublicKey.txt"
fi
scripts/build-dmg.sh "$app" "$stage/$dmg"
(cd "$stage" && shasum -a 256 "$dmg" > "$dmg.sha256")
(cd "$stage" && shasum -a 256 "$zip" > "$zip.sha256")

# Replace attachments only after the new DMG, ZIP and its sidecars are ready.
rm -f "dist/$zip.sig"
mv "$stage/$dmg" "$stage/$dmg.sha256" dist/
mv "$stage/$zip.sha256" dist/
mv "$stage/$zip" dist/
if [[ $# -eq 1 ]]; then
    mv "$stage/$zip.sig" dist/
fi
echo "$PWD/dist/$dmg"
echo "$PWD/dist/$dmg.sha256"
echo "$PWD/dist/$zip"
echo "$PWD/dist/$zip.sha256"
if [[ $# -eq 1 ]]; then
    echo "$PWD/dist/$zip.sig"
fi
