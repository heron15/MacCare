#!/bin/bash
# Builds MacCare.app. Does not install or launch it.
#
#   OUTPUT_DIR     where the app is written (default: dist)
#   SCRATCH_DIR    Swift build folder (default: .build)
#   OCR_DIR        built Bangla reader (default: .build/ocr, created when missing)
#   WEBP_DIR       built WebP writer (default: .build/webp, created when missing)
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
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE.txt"
cp "$root/NOTICE.md" "$app/Contents/Resources/"
cp "$root/Resources/Developer.jpg" "$app/Contents/Resources/Developer.jpg"

# The program that reads Bangla for Copy Text, with its language model.
reader="${OCR_DIR:-$root/.build/ocr}"
OCR_DIR="$reader" "$root/scripts/build-ocr.sh"
mkdir -p "$app/Contents/Helpers" "$app/Contents/Resources/BanglaReader"
cp "$reader/BanglaReader" "$app/Contents/Helpers/BanglaReader"
cp "$reader/ben.traineddata" "$reader"/*-LICENSE.txt "$app/Contents/Resources/BanglaReader/"

# The program that writes WebP for Image Tools.
writer="${WEBP_DIR:-$root/.build/webp}"
WEBP_DIR="$writer" "$root/scripts/build-webp.sh"
mkdir -p "$app/Contents/Resources/WebPWriter"
cp "$writer/WebPWriter" "$app/Contents/Helpers/WebPWriter"
cp "$writer/libwebp-LICENSE.txt" "$app/Contents/Resources/WebPWriter/"

codesign --force --options runtime --sign "${identity:--}" "$app/Contents/Helpers/BanglaReader"
codesign --force --options runtime --sign "${identity:--}" "$app/Contents/Helpers/WebPWriter"
codesign --force --options runtime --entitlements "$root/Resources/MacCare.entitlements" --sign "${identity:--}" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
