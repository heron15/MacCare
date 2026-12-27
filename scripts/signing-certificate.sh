#!/bin/bash
# Creates the certificate that releases are signed with. Run once. An existing certificate is never replaced.
#
# macOS remembers permissions such as Screen Recording for the certificate of an app. With the same one in every
# release, they stay after an update. It names only the app, so nothing about you is published. It is not from Apple,
# so macOS still asks before the app is opened for the first time.
#
# Kept in ~/.config/maccare/signing.p12, or in the file named by MACCARE_CERTIFICATE. Keep a copy somewhere safe and
# never commit it: with another certificate, everyone has to give the permissions again.
set -euo pipefail

file="${MACCARE_CERTIFICATE:-$HOME/.config/maccare/signing.p12}"
[ ! -e "$file" ] || { echo "$file already exists."; exit 0; }

umask 077
mkdir -p "$(dirname "$file")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cat > "$work/request" <<END
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = MacCare
[usage]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
END
/usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 9125 -config "$work/request" -keyout "$work/key" -out "$work/certificate" 2>/dev/null
# The file is protected by its permissions, like the update key. The password is only there because macOS needs one.
/usr/bin/openssl pkcs12 -export -name MacCare -inkey "$work/key" -in "$work/certificate" -passout pass:maccare -out "$work/signing.p12"
mv -n "$work/signing.p12" "$file"
echo "Created $file. Keep a copy somewhere safe."
