#!/bin/bash
# Puts everything that xcodebuild complained about into one note on GitHub, so
# that nobody has to search a long log.
#
#   ios/report_problems.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  problems=$(grep -E "error:|warning:|\*\* (TEST|BUILD)|Executed|, (daylight|evening): " "$log" \
    | sort -u | cut -c1-900 | head -c 60000 | iconv -c -t utf-8 || true)
  if grep -q "FAILED \*\*" "$log" && ! grep -q "error:" "$log"; then
    # A compiler that crashes explains itself only at the end of its output.
    problems+=$'\n'$(grep -v "^ *cd \|^ *builtin-\|^ *export " "$log" \
      | cut -c1-400 | tail -n 120 | head -c 40000 | iconv -c -t utf-8)
  fi
  problems=${problems//'%'/'%25'}
  problems=${problems//$'\r'/}
  problems=${problems//$'\n'/'%0A'}
  echo "::error title=Everything in $log::${problems:-Nothing}"
done
