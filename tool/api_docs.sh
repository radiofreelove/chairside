#!/usr/bin/env bash
set -euo pipefail

for pkg in \
  packages/chairside_core \
  packages/chairside_a2ui \
  packages/chairside_engine \
  apps/chairside_site \
  apps/chairside_app; do
  echo "Checking dart doc for $pkg"
  rm -rf /tmp/chairside-doc-check
  (cd "$pkg" && dart doc --validate-links --output /tmp/chairside-doc-check)
done
rm -rf /tmp/chairside-doc-check
