#!/bin/bash
# Shows everything that xcodebuild complained about, so that nobody has to
# search a long log. The log of the step has all of it. GitHub cuts the note
# beside the run after about 4,000 characters.
#
#   ios/report_problems.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  # Below its own complaint, Xcode says what it looked for and what it found.
  problems=$(awk '
    /^xcodebuild: error:/ { explains = 20 }
    /^COMPLAINT |error:|warning:|\*\* (TEST|BUILD|ARCHIVE)|Executed/ || explains-- > 0 {
      if (!seen[$0]++) print
    }' "$log" | iconv -c -t utf-8 || true)
  if grep -q "FAILED \*\*" "$log" && ! grep -q "error:" "$log"; then
    # A compiler that crashes explains itself only at the end of its output.
    problems+=$'\n'$(grep -v "^ *cd \|^ *builtin-\|^ *export " "$log" \
      | cut -c1-400 | tail -n 120 | iconv -c -t utf-8)
  fi
  echo "::group::Everything in $log"
  # GitHub would carry out a line that looks like one of its commands. Until it
  # reads the token again, it only shows what it reads.
  token=$(openssl rand -hex 16)
  echo "::stop-commands::$token"
  echo "${problems:-Nothing}"
  echo "::$token::"
  echo "::endgroup::"

  note=$(cut -c1-600 <<<"${problems:-Nothing}" | head -c 4000 | iconv -c -t utf-8)
  note=${note//'%'/'%25'}
  note=${note//$'\r'/}
  note=${note//$'\n'/'%0A'}
  echo "::error title=The first problems in $log::$note"
done
