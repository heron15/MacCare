#!/bin/bash
# Builds MacCare.app and packs it into dist/MacCare-<version>.dmg. Does not install anything.
# Accepts the same settings as build-app.sh.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
version="$(plutil -extract CFBundleShortVersionString raw "$root/Resources/Info.plist")"
image="$output/MacCare-$version.dmg"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

OUTPUT_DIR="$work" "$root/scripts/build-app.sh"
ln -s /Applications "$work/Applications"

mkdir -p "$output"
hdiutil create -quiet -ov -volname MacCare -srcfolder "$work" -fs HFS+ -format UDZO "$image"
hdiutil verify -quiet "$image"
echo "Created $image"
