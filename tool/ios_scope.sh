#!/usr/bin/env bash
set -euo pipefail

HEAD_REF="${GITHUB_HEAD_REF:-}"
BASE_REF="${GITHUB_BASE_REF:-main}"

if [[ "$HEAD_REF" == stitch/* ]]; then
  echo "should_smoke=false"
  exit 0
fi

if CHANGED=$(git diff --no-renames --name-only "origin/${BASE_REF}...HEAD" 2>/dev/null); then
  :
elif ! git rev-parse --verify --quiet "origin/${BASE_REF}" >/dev/null && \
     CHANGED=$(git diff --no-renames --name-only HEAD~1...HEAD 2>/dev/null); then
  :
else
  echo "WARNING: git diff failed; failing closed to should_smoke=true." >&2
  echo "should_smoke=true"
  exit 0
fi
if grep -qE '^(pubspec\.lock|assets/|apps/chairside_app/|packages/chairside_core/|packages/chairside_a2ui/|\.github/workflows/ios-release\.yml$|tool/ios_scope\.sh$|config/ios_host_lock\.json$)' <<< "$CHANGED"; then
  echo "should_smoke=true"
else
  echo "should_smoke=false"
fi
