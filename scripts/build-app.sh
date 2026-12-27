#!/bin/bash
# Builds MacCare.app. Does not install or launch it.
#
#   OUTPUT_DIR     where the app is written (default: dist)
#   SCRATCH_DIR    Swift build folder (default: .build)
#   OCR_DIR        built Bangla reader (default: .build/ocr, created when missing)
#   WEBP_DIR       built WebP writer (default: .build/webp, created when missing)
#   SIGN_IDENTITY  codesign identity. Default: the certificate of the releases (see signing-certificate.sh),
#                  else your first Apple Development certificate, or "-" (no certificate) if you have none.
#                  With "-", macOS forgets permissions such as Screen Recording after every rebuild.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
scratch="${SCRATCH_DIR:-$root/.build}"
app="$output/MacCare.app"

identity="${SIGN_IDENTITY:-}"
certificate="${MACCARE_CERTIFICATE:-$HOME/.config/maccare/signing.p12}"
sign=(codesign --force --options runtime)
if [ -z "$identity" ] && [ -f "$certificate" ]; then
    # A keychain that only exists while this runs, so your own ones stay as they are and nothing asks for a password.
    keys="$(mktemp -d)"
    keychain="$keys/signing.keychain-db"
    trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$keys"' EXIT
    security create-keychain -p maccare "$keychain"
    security set-keychain-settings "$keychain"
    security unlock-keychain -p maccare "$keychain"
    security import "$certificate" -k "$keychain" -P maccare -T /usr/bin/codesign > /dev/null
    security set-key-partition-list -S apple-tool:,apple: -s -k maccare "$keychain" > /dev/null
    identity="$(security find-identity -p codesigning "$keychain" | awk '/"MacCare"/ { print $2; exit }')"
    [ -n "$identity" ] || { echo "$certificate holds no certificate for MacCare." >&2; exit 1; }
    sign+=(--keychain "$keychain")
elif [ -z "$identity" ]; then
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

"${sign[@]}" --sign "${identity:--}" "$app/Contents/Helpers/BanglaReader"
"${sign[@]}" --sign "${identity:--}" "$app/Contents/Helpers/WebPWriter"
"${sign[@]}" --entitlements "$root/Resources/MacCare.entitlements" --sign "${identity:--}" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
