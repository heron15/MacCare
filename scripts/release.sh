#!/bin/bash
# Publishes the version in Info.plist as a GitHub release with MacCare.dmg attached.
# Raise CFBundleShortVersionString, commit and push first.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"

[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch --quiet origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "HEAD must match origin/main. Push or pull first." >&2; exit 1; }

swift test --scratch-path "${SCRATCH_DIR:-$root/.build}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Signed without a certificate, because a development certificate would publish your email address.
SIGN_IDENTITY=- OUTPUT_DIR="$work" scripts/make-dmg.sh
# The name stays the same so that the "latest" download link always works.
mv "$work/MacCare-$version.dmg" "$work/MacCare.dmg"

gh release create "v$version" "$work/MacCare.dmg" --target "$(git rev-parse HEAD)" --title "MacCare $version" --generate-notes
