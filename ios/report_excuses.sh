#!/bin/bash
# Names every complaint of Apple's audit that does not count, with its reason.
# Our own tests write these lines, and the shorter log of a step leaves them out.
#
#   ios/report_excuses.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  echo "::group::Complaints in $log that do not count"
  { grep "^LET PASS " "$log" || true; } | cut -c1-600 | sort | uniq -c
  echo "::endgroup::"
done
