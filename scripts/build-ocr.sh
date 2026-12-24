#!/bin/bash
# Builds BanglaReader, the small program that reads Bangla text (macOS itself cannot).
# Its engine, Tesseract, is downloaded at a fixed version, checked and built in, so nothing has to be installed.
#
#   OCR_DIR   where the result is kept (default: .build/ocr). Does nothing if it is up to date.
#   CMAKE     cmake to use. Default: the one in PATH, or the one of the Android SDK.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OCR_DIR:-$root/.build/ocr}"
helper="$root/Helpers/BanglaReader/main.cpp"
version="$(cat "$0" "$helper" | shasum -a 256)"
[ "$(cat "$output/version" 2>/dev/null)" = "$version" ] && exit 0

cmake="${CMAKE:-$(command -v cmake || ls -d "$HOME"/Library/Android/sdk/cmake/*/bin/cmake 2>/dev/null | tail -1 || true)}"
[ -n "$cmake" ] || { echo "cmake is needed to build the Bangla text recognition: brew install cmake" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fetch() { # url, sha256, file
    curl --fail --silent --show-error --location --retry 2 --output "$work/$3" "$1"
    echo "$2  $work/$3" | shasum -a 256 --check --quiet
}
unpack() { mkdir "$work/$2" && tar xzf "$work/$1" -C "$work/$2" --strip-components 1; }

fetch https://github.com/DanBloomberg/leptonica/releases/download/1.87.0/leptonica-1.87.0.tar.gz \
    c73363397f96eb1295602bf44d708a994ad42046c791bf03ea0505d829bdb6a7 leptonica.tgz
fetch https://github.com/tesseract-ocr/tesseract/archive/refs/tags/5.5.6.tar.gz \
    0344a7f4dee60cb59aa3898537db71e704657e7ed5d1ab3d4abf21f15c8a6cdd tesseract.tgz
fetch https://github.com/tesseract-ocr/tessdata_best/raw/main/ben.traineddata \
    1cd0129288d1f74f6661c35e638e487bd146a66bb732ecd9e011e48dcb0df623 ben.traineddata
unpack leptonica.tgz leptonica
unpack tesseract.tgz tesseract

options=(
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DCMAKE_OSX_ARCHITECTURES=arm64
    -DBUILD_SHARED_LIBS=OFF -DCMAKE_INSTALL_PREFIX="$work/install"
)
jobs="$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || echo 4)"
log="$work/build.log"
build() { "$@" >> "$log" 2>&1 || { tail -30 "$log" >&2; exit 1; }; }

# BanglaReader gets plain bitmaps, so no image format libraries are needed.
build "$cmake" -S "$work/leptonica" -B "$work/leptonica-build" "${options[@]}" -DBUILD_PROG=OFF \
    -DENABLE_ZLIB=OFF -DENABLE_PNG=OFF -DENABLE_GIF=OFF -DENABLE_JPEG=OFF -DENABLE_TIFF=OFF -DENABLE_WEBP=OFF -DENABLE_OPENJPEG=OFF
build "$cmake" --build "$work/leptonica-build" -j "$jobs" --target install
build "$cmake" -S "$work/tesseract" -B "$work/tesseract-build" "${options[@]}" -DCMAKE_PREFIX_PATH="$work/install" \
    -DBUILD_TRAINING_TOOLS=OFF -DDISABLED_LEGACY_ENGINE=ON -DDISABLE_CURL=ON -DDISABLE_ARCHIVE=ON -DDISABLE_TIFF=ON \
    -DOPENMP_BUILD=OFF -DGRAPHICS_DISABLED=ON -DENABLE_NATIVE=OFF -DINSTALL_CONFIGS=OFF
build "$cmake" --build "$work/tesseract-build" -j "$jobs" --target libtesseract

mkdir -p "$output"
build clang++ -std=c++17 -O2 -Wall -arch arm64 -mmacosx-version-min=15.0 -Wl,-dead_strip \
    -I "$work/tesseract/include" -I "$work/tesseract-build/include" "$helper" \
    "$(find "$work/tesseract-build" -name 'libtesseract*.a')" "$(find "$work/install" -name 'libleptonica*.a')" \
    -o "$work/BanglaReader"
strip -x -o "$output/BanglaReader" "$work/BanglaReader"
cp "$work/ben.traineddata" "$output/"
cp "$work/tesseract/LICENSE" "$output/Tesseract-LICENSE.txt"
cp "$work/leptonica/leptonica-license.txt" "$output/Leptonica-LICENSE.txt"
echo "$version" > "$output/version"
echo "Built $output/BanglaReader"
