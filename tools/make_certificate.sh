#!/bin/zsh
# Makes the self-signed certificate that releases are signed with. Run it once.
#
# macOS ties the Screen Recording permission to the signature. An ad hoc signature
# changes with every build, so people would have to grant it again after every update.
# This one stays the same and names nobody.
#
# It lives in its own keychain, outside the repository. Back that folder up and keep it
# private: without it, the next update looks like a different app.
set -euo pipefail
umask 077
folder="${SIGNING_FOLDER:-$HOME/Library/Application Support/Karecik Signing}"
keychain="$folder/signing.keychain-db"
[[ ! -e "$keychain" ]] || { echo "already there: $keychain"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$folder"
openssl rand -hex 24 > "$folder/password"
password=$(<"$folder/password")

cat > "$work/request.cnf" <<'EOF'
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = Karecik
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
/usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 7300 -config "$work/request.cnf" \
  -keyout "$work/key.pem" -out "$work/certificate.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name Karecik -inkey "$work/key.pem" -in "$work/certificate.pem" \
  -out "$work/identity.p12" -passout "file:$folder/password"

security create-keychain -p "$password" "$keychain"
security set-keychain-settings "$keychain"
security import "$work/identity.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
echo "made $keychain"
