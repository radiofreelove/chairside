#!/usr/bin/env bash
# Checks a built Editor before it is deployed: one script tag that loads the
# bootstrap file, the response headers in place with one strict security
# policy, every font bundled, no source maps of the Editor's own code, and no
# secret Supabase key anywhere in the files.
#
# Usage: bash apps/editor/tool/check_build.sh <build directory>
set -euo pipefail

dir="${1:?usage: check_build.sh <build directory>}"
fail() {
  echo "check_build: $1" >&2
  exit 1
}

for file in index.html flutter_bootstrap.js _headers; do
  [ -f "$dir/$file" ] || fail "$file is missing from the build"
done
# With --web-content-hash the manifest's name carries a hash.
manifest="$(compgen -G "$dir/assets/FontManifest*.json" | head -n 1 || true)"
[ -n "$manifest" ] || fail "the font manifest is missing from the build"

scripts="$(grep -o '<script[^>]*>' "$dir/index.html" || true)"
[ "$(printf '%s\n' "$scripts" | grep -c '<script')" = 1 ] ||
  fail "index.html must have exactly one script tag"
printf '%s' "$scripts" | grep -q 'src="flutter_bootstrap.js"' ||
  fail "the only script in index.html must load flutter_bootstrap.js"
grep -q '<script src="flutter_bootstrap.js" async></script>' "$dir/index.html" ||
  fail "the script tag in index.html must be empty (no inline code)"

[ "$(grep -c '^  Content-Security-Policy:' "$dir/_headers")" = 1 ] ||
  fail "_headers must set one Content-Security-Policy"
grep -q "script-src 'self' 'wasm-unsafe-eval';" "$dir/_headers" ||
  fail "script-src must be 'self' 'wasm-unsafe-eval' only"
if grep -q "'unsafe-eval'" "$dir/_headers"; then
  fail "_headers must not allow 'unsafe-eval'"
fi

for family in 'Atkinson Hyperlegible Next' 'Atkinson Hyperlegible Mono' 'Source Serif 4'; do
  grep -q "packages/chairside_fonts/$family" "$manifest" ||
    fail "the font $family is not bundled"
done

if compgen -G "$dir/main.dart*.js.map" >/dev/null; then
  fail "source maps of the Editor's own code must not ship"
fi

# The client library contains the bare prefix; a real key has more after it.
if grep -rEq 'sb_secret_[A-Za-z0-9_-]{8,}' "$dir"; then
  fail "the build contains a secret Supabase key"
fi

echo "check_build: the Editor build passed every check."
