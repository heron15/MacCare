#!/bin/bash
# Publishes the version in Info.plist as a GitHub release, with MacCare.dmg for people and MacCare.zip for the app's own updates.
# Raise CFBundleShortVersionString, describe the version in CHANGELOG.md, commit and push first.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"

notes="$(awk -v title="## $version" '$0 == title { found = 1; next } /^## / { found = 0 } found' CHANGELOG.md)"
[ -n "$notes" ] || { echo "Describe $version in CHANGELOG.md first." >&2; exit 1; }
[ "$(swift scripts/update-key.swift public 2>/dev/null)" = "$(sed -n 's/.*static let updateKey = "\(.*\)".*/\1/p' Sources/MacCare/Features/About/AppInfo.swift)" ] \
    || { echo "The key in ~/.config/maccare/update-key does not match updateKey in AppInfo.swift." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch --quiet origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "HEAD must match origin/main. Push or pull first." >&2; exit 1; }

swift test --scratch-path "${SCRATCH_DIR:-$root/.build}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Signed without a certificate, because a development certificate would publish your email address.
# The zip holds the same app. Installed copies update themselves from it, without opening a disk image.
SIGN_IDENTITY=- OUTPUT_DIR="$work" ARCHIVE="$work/MacCare.zip" scripts/make-dmg.sh
# The name stays the same so that the "latest" download link always works.
mv "$work/MacCare-$version.dmg" "$work/MacCare.dmg"

# Installed copies only accept an update that carries this signature.
swift scripts/update-key.swift sign "$work/MacCare.zip" > "$work/MacCare.zip.sig"

gh release create "v$version" "$work/MacCare.dmg" "$work/MacCare.zip" "$work/MacCare.zip.sig" --target "$(git rev-parse HEAD)" --title "MacCare $version" --notes "$notes"
