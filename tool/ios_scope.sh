#!/usr/bin/env bash
set -euo pipefail

HEAD_REF="${GITHUB_HEAD_REF:-}"
BASE_REF="${GITHUB_BASE_REF:-main}"

if [[ "$HEAD_REF" == stitch/* ]]; then
  echo "should_smoke=false"
  exit 0
fi

CHANGED=$(git diff --name-only "origin/${BASE_REF}...HEAD" 2>/dev/null || git diff --name-only HEAD~1...HEAD 2>/dev/null || true)
if grep -qE '^(pubspec\.lock|apps/chairside_app/ios/|assets/)' <<< "$CHANGED"; then
  echo "should_smoke=true"
else
  echo "should_smoke=false"
fi
