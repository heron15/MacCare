#!/bin/bash
# Builds WebPWriter, the small program that writes WebP pictures (macOS can only read them).
# Its encoder, libwebp, is downloaded at a fixed version, checked and built in, so nothing has to be installed.
#
#   WEBP_DIR   where the result is kept (default: .build/webp). Does nothing if it is up to date.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${WEBP_DIR:-$root/.build/webp}"
helper="$root/Helpers/WebPWriter/main.c"
version="$(cat "$0" "$helper" | shasum -a 256)"
[ "$(cat "$output/version" 2>/dev/null)" = "$version" ] && exit 0

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl --fail --silent --show-error --location --retry 2 --output "$work/libwebp.tgz" \
    https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz
echo "e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564  $work/libwebp.tgz" | shasum -a 256 --check --quiet
mkdir "$work/libwebp"
tar xzf "$work/libwebp.tgz" -C "$work/libwebp" --strip-components 1

mkdir -p "$output"
clang -std=c11 -O2 -Wall -arch arm64 -mmacosx-version-min=15.0 -Wl,-dead_strip -DNDEBUG -I "$work/libwebp" \
    "$helper" "$work"/libwebp/src/{enc,dsp,utils}/*.c "$work"/libwebp/sharpyuv/*.c -o "$work/WebPWriter"
strip -x -o "$output/WebPWriter" "$work/WebPWriter"
cp "$work/libwebp/COPYING" "$output/libwebp-LICENSE.txt"
echo "$version" > "$output/version"
echo "Built $output/WebPWriter"
