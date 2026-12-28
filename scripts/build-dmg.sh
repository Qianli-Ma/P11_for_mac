#!/bin/bash
set -euo pipefail
app=$1
output=$2
stage=$(mktemp -d "$(dirname "$output")/.image.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/root"
ditto "$app" "$stage/root/P11 Packager.app"
ln -s /Applications "$stage/root/Applications"
chmod 755 "$stage/root"
# Build without mounting a temporary volume (also works on headless runners).
hdiutil makehybrid -hfs -hfs-volume-name "P11 Packager" -o "$stage/raw.dmg" "$stage/root"
hdiutil convert "$stage/raw.dmg" -format UDZO -o "$stage/package.dmg"
if [[ -n "${P11_SIGN_IDENTITY:-}" ]]; then
    codesign --sign "$P11_SIGN_IDENTITY" --timestamp --identifier org.p11.generator.dmg "$stage/package.dmg"
    codesign --verify --strict "$stage/package.dmg"
fi
hdiutil verify "$stage/package.dmg"
mv "$stage/package.dmg" "$output"
