#!/bin/sh
set -eu
output=$1
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
xcrun swift -module-cache-path "$temp/modules" "$(dirname "$0")/draw-icon.swift" "$output"
