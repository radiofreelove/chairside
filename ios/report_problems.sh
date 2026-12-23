#!/bin/bash
# Shows everything that xcodebuild complained about, so that nobody has to
# search a long log. The log of the step has all of it. GitHub cuts the note
# beside the run after about 4,000 characters.
#
#   ios/report_problems.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  problems=$(grep -E "^COMPLAINT |error:|warning:|\*\* (TEST|BUILD|ARCHIVE)|Executed" "$log" \
    | awk '!seen[$0]++' | iconv -c -t utf-8 || true)
  if grep -q "FAILED \*\*" "$log" && ! grep -q "error:" "$log"; then
    # A compiler that crashes explains itself only at the end of its output.
    problems+=$'\n'$(grep -v "^ *cd \|^ *builtin-\|^ *export " "$log" \
      | cut -c1-400 | tail -n 120 | iconv -c -t utf-8)
  fi
  echo "::group::Everything in $log"
  # A line that starts like a command would be carried out.
  echo "${problems:-Nothing}" | sed 's/^::/ ::/'
  echo "::endgroup::"

  note=$(cut -c1-600 <<<"${problems:-Nothing}" | head -c 4000 | iconv -c -t utf-8)
  note=${note//'%'/'%25'}
  note=${note//$'\r'/}
  note=${note//$'\n'/'%0A'}
  echo "::error title=The first problems in $log::$note"
done
