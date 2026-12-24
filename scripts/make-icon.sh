#!/bin/bash
# Regenerates Resources/AppIcon.icns. Only needed after changing the logo.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir "$work/AppIcon.iconset"
swiftc "$root/Sources/MacCare/DesignSystem/LogoMark.swift" "$root/scripts/icon/main.swift" -o "$work/make-icon"
"$work/make-icon" "$work/AppIcon.iconset"
iconutil --convert icns "$work/AppIcon.iconset" --output "$root/Resources/AppIcon.icns"
echo "Wrote Resources/AppIcon.icns"
