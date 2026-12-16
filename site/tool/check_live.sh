#!/usr/bin/env bash
# Checks a deployed copy of readchairside.com over HTTPS.
#
# Usage: bash site/tool/check_live.sh https://preview.readchairside.com
#
# For every page: status 200, exactly one Content-Security-Policy that forbids
# scripts, the other security headers, and no script tag in the body. Also
# checks the not-found page, and that only the preview hostname sends the
# noindex header.
# Waits up to five minutes for a new hostname's certificate. Exits 1 on any
# failure.
set -euo pipefail

base="${1:?Give the site origin, for example https://preview.readchairside.com}"
base="${base%/}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

fail() {
  echo "FAIL $1" >&2
  failures=$((failures + 1))
}

for attempt in $(seq 1 10); do
  if curl -fsS -o /dev/null "$base/"; then
    break
  fi
  if [ "$attempt" = 10 ]; then
    echo "FAIL $base/ did not answer over HTTPS after 10 tries" >&2
    exit 1
  fi
  echo "Waiting for $base to answer (try $attempt of 10)"
  sleep 30
done

fetch() {
  # fetch PATH -> writes $work/headers and $work/body, prints the status code
  curl -sS -D "$work/headers" -o "$work/body" -w '%{http_code}' "$base$1"
}

header_count() {
  grep -ci "^$1:" "$work/headers" || true
}

header_value() {
  grep -i "^$1:" "$work/headers" | head -n 1 | cut -d: -f2- | tr -d '\r' | sed 's/^ *//'
}

check_headers() {
  local path="$1"
  [ "$(header_count content-security-policy)" = 1 ] ||
    fail "$path sends $(header_count content-security-policy) Content-Security-Policy headers, expected 1"
  header_value content-security-policy | grep -q "script-src 'none'" ||
    fail "$path policy does not forbid scripts"
  header_value content-security-policy | grep -q "default-src 'none'" ||
    fail "$path policy does not default to none"
  header_value strict-transport-security | grep -q 'max-age=' ||
    fail "$path has no Strict-Transport-Security"
  header_value x-content-type-options | grep -qi 'nosniff' ||
    fail "$path has no X-Content-Type-Options nosniff"
  header_value referrer-policy | grep -q 'no-referrer' ||
    fail "$path has no Referrer-Policy no-referrer"
  header_value permissions-policy | grep -q 'camera=()' ||
    fail "$path has no Permissions-Policy"
  header_value x-frame-options | grep -qi 'deny' ||
    fail "$path has no X-Frame-Options DENY"
  if grep -qi '<script' "$work/body"; then
    fail "$path contains a script tag"
  fi
  if [ "$(header_count set-cookie)" != 0 ]; then
    fail "$path sets a cookie"
  fi
  case "$base" in
    https://preview.*)
      header_value x-robots-tag | grep -q 'noindex' || fail "$path on the preview hostname is missing noindex"
      ;;
    *)
      [ "$(header_count x-robots-tag)" = 0 ] || fail "$path sends X-Robots-Tag on a public hostname"
      ;;
  esac
}

for path in / /about /editorial-standards /corrections /accessibility /privacy /support; do
  status="$(fetch "$path")"
  [ "$status" = 200 ] || fail "$path returned $status, expected 200"
  check_headers "$path"
  echo "checked $path ($status)"
done

status="$(fetch /no-such-page)"
[ "$status" = 404 ] || fail "/no-such-page returned $status, expected 404"
check_headers /no-such-page
echo "checked /no-such-page ($status)"

stylesheet="$(curl -fsS "$base/" | grep -o '/assets/styles\.[0-9a-f]*\.css' | head -n 1 || true)"
if [ -z "$stylesheet" ]; then
  fail "the home page links no stylesheet"
else
  status="$(fetch "$stylesheet")"
  [ "$status" = 200 ] || fail "$stylesheet returned $status"
  header_value cache-control | grep -q immutable || fail "$stylesheet is not cached as immutable"
  echo "checked $stylesheet ($status)"
fi

for path in /fonts/source-serif-4-latin.woff2 /favicon.svg /apple-touch-icon.png /social-card.png /robots.txt /sitemap.xml /.well-known/security.txt; do
  status="$(fetch "$path")"
  [ "$status" = 200 ] || fail "$path returned $status, expected 200"
  [ "$(header_count set-cookie)" = 0 ] || fail "$path sets a cookie"
  echo "checked $path ($status)"
done

if [ "$failures" != 0 ]; then
  echo "$failures check(s) failed on $base" >&2
  exit 1
fi
echo "All live checks passed on $base"
