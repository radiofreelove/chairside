#!/bin/sh
# Builds the API documentation of every package and fails on any warning.
#
# Use: tool/api_docs.sh [FOLDER]
#
# `dart doc` finds no package at the root of a workspace, and it ends well even
# with warnings. So this documents each package and reads the last lines.
set -eu
cd "$(dirname "$0")/.."
out=${1:-build/api}
mkdir -p "$out"
out=$(cd "$out" && pwd)

# The tool needs to know where Flutter is, or it cannot read the design twin.
flutter=$(readlink -f "$(command -v flutter)")
export FLUTTER_ROOT="${FLUTTER_ROOT:-$(dirname "$(dirname "$flutter")")}"

set --
for package in packages/chairside_core packages/chairside_engine \
  apps/chairside_site apps/chairside_flutter; do
  name=$(basename "$package")
  (cd "$package" && dart doc --validate-links --output "$out/$name" .) \
    > "$out/$name.log" 2>&1 &
  set -- "$@" "$!:$name"
done

failed=0
for job do
  pid=${job%%:*}
  name=${job#*:}
  log="$out/$name.log"
  if wait "$pid" && grep -q "Found 0 warnings and 0 errors" "$log"; then
    echo "$name: no warnings"
  else
    cat "$log"
    failed=1
  fi
done
exit "$failed"
