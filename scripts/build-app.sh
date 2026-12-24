#!/bin/bash
# Builds MacCare.app. Does not install or launch it.
#
#   OUTPUT_DIR     where the app is written (default: dist)
#   SCRATCH_DIR    Swift build folder (default: .build)
#   SIGN_IDENTITY  codesign identity. Default: your first Apple Development certificate, or "-"
#                  (signed for this Mac only) if you have none. With "-", macOS forgets permissions
#                  such as Screen Recording after every rebuild.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
scratch="${SCRATCH_DIR:-$root/.build}"
app="$output/MacCare.app"

identity="${SIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
    identity="$(security find-identity -v -p codesigning | awk '/Apple Development/ { print $2; exit }')"
fi

build=(swift build --package-path "$root" --scratch-path "$scratch" --configuration release --product MacCare)
"${build[@]}"
binary="$("${build[@]}" --show-bin-path)/MacCare"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/MacCare"
cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --entitlements "$root/Resources/MacCare.entitlements" --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
