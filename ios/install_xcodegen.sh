#!/bin/bash
# Downloads a pinned release of XcodeGen, checks its SHA-256 digest, unpacks it
# into a persistent folder, adds its bin folder to GITHUB_PATH, and prints the
# version.
set -euo pipefail

version="2.49.1"
sha256="85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b"
url="https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

archive="$work/xcodegen.zip"
curl --fail --show-error --location --silent --output "$archive" "$url"
printf '%s  %s\n' "$sha256" "$archive" | shasum -a 256 -c -

install_dir="${XCODEGEN_INSTALL_DIR:-${RUNNER_TEMP:-/tmp}/xcodegen-$version}"
rm -rf "$install_dir"
mkdir -p "$install_dir"
unzip -q "$archive" -d "$install_dir"

bin_dir="$install_dir/xcodegen/bin"
if [ ! -f "$bin_dir/xcodegen" ]; then
  echo "::error::xcodegen binary is missing from the unpacked archive."
  exit 1
fi
chmod +x "$bin_dir/xcodegen"

if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$bin_dir" >> "$GITHUB_PATH"
fi

"$bin_dir/xcodegen" --version
