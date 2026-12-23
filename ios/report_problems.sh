#!/bin/bash
# Puts everything that xcodebuild complained about into one note on GitHub, so
# that nobody has to search a long log.
#
#   ios/report_problems.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  problems=$(grep -E "error:|warning:|\*\* (TEST|BUILD)|Executed|, (daylight|evening): " "$log" \
    | sort -u | head -c 60000 | iconv -c -t utf-8 || true)
  problems=${problems//'%'/'%25'}
  problems=${problems//$'\r'/}
  problems=${problems//$'\n'/'%0A'}
  echo "::error title=Everything in $log::${problems:-Nothing}"
done
