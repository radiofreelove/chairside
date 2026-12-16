#!/usr/bin/env bash
# Checks that the Editor's address answers only through Cloudflare Access:
# a request without an Access session must be sent to the Access sign-in
# page (302 or 303 to *.cloudflareaccess.com) or refused (401 or 403). The
# Editor itself answering (any 2xx) fails the check.
#
# Before the owner attaches the hostname, which happens only after the
# Access application exists, the address does not resolve or does not reach
# the Worker; that is reported and is not a failure.
#
# Usage: bash apps/editor/tool/check_access.sh https://desk.readchairside.com/
set -uo pipefail

url="${1:?usage: check_access.sh <url>}"

result="$(curl -sS -o /dev/null --max-time 20 -w '%{http_code} %{redirect_url}' "$url" 2>&1)"
status=$?
if [ "$status" = 6 ]; then
  echo "check_access: $url does not resolve yet. Attach the custom domain once the Access application protects it (docs/setup/accounts.md)."
  exit 0
fi
if [ "$status" != 0 ]; then
  echo "check_access: the request failed: $result" >&2
  exit 1
fi

read -r code location <<<"$result"
case "$code" in
  302 | 303)
    if [[ "$location" =~ ^https://[a-z0-9-]+\.cloudflareaccess\.com/ ]]; then
      echo "check_access: $url sends visitors to Cloudflare Access sign-in."
      exit 0
    fi
    echo "check_access: $url redirects to $location, not to Cloudflare Access." >&2
    exit 1
    ;;
  401 | 403)
    echo "check_access: $url refuses visitors without an Access session ($code)."
    exit 0
    ;;
  2*)
    echo "check_access: $url answered $code without Cloudflare Access in front. Detach the custom domain until an Access application protects it." >&2
    exit 1
    ;;
  *)
    echo "check_access: $url answered $code; the custom domain is probably not attached yet (docs/setup/accounts.md)."
    exit 0
    ;;
esac
