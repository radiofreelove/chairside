#!/usr/bin/env bash
# Makes a new Ed25519 key pair for signing editions.
#
# Run it on a computer you trust (or in Google Cloud Shell), never in CI,
# and never inside a git checkout. Needs OpenSSL 3.
#
# Usage: bash make_edition_key.sh [directory]
#
# Writes edition-signing-key-YYYY-MM.pem (the private key, readable only by
# you) into the directory, default the current one, and prints the key ID
# and the public key. What to do next is in docs/setup/accounts.md (first
# key) and docs/operations.md (rotating the signing key).
set -euo pipefail

dir="${1:-.}"
if [ ! -d "$dir" ]; then
  echo "No such directory: $dir" >&2
  exit 1
fi
if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Refusing to write a private key inside a git checkout ($dir)." >&2
  echo "Choose a directory outside any repository." >&2
  exit 1
fi
version="$(openssl version 2>/dev/null || true)"
case "$version" in
  "OpenSSL 3"*) ;;
  *)
    echo "Needs OpenSSL 3; found: ${version:-none}" >&2
    exit 1
    ;;
esac

key_id="$(date -u +%Y-%m)"
file="$dir/edition-signing-key-$key_id.pem"
if [ -e "$file" ]; then
  echo "$file already exists; not overwriting it." >&2
  exit 1
fi

umask 077
openssl genpkey -algorithm ed25519 -out "$file"
public="$(openssl pkey -in "$file" -pubout -outform DER | tail -c 32 | base64 | tr -d '\n')"

echo "Key ID: $key_id"
echo "Public key: $public"
echo "Private key: $file"
echo
echo "Next:"
echo "1. Add \"$key_id\": \"$public\" to config/edition_keys.json and to"
echo "   trustedEditionKeys in packages/chairside_model/lib/src/verify.dart."
echo "2. Paste the whole private key file, including the BEGIN and END lines,"
echo "   into the EDITION_SIGNING_KEY repository secret."
echo "3. Keep one offline copy of the private key (for example on an"
echo "   encrypted USB drive), then delete this file."
