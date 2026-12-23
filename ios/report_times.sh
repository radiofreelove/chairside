#!/bin/bash
# Says where the time of a test run went: how long each test took, and which
# kinds of steps took the longest in all of them together.
#
#   ios/report_times.sh LOG...
set -euo pipefail

for log in "$@"; do
  [ -f "$log" ] || continue
  echo "::group::Times in $log"
  # Every step of a test that uses the screen starts with "t = 12.34s".
  awk '
    / t = +[0-9.]+s / {
      now = $0; sub(/^.* t = +/, "", now); sub(/s .*$/, "", now); now += 0
      if (step != "" && now >= last) { total[step] += now - last; times[step]++ }
      step = $0; sub(/^.* t = +[0-9.]+s +/, "", step)
      # Names and numbers would make every step its own kind.
      gsub(/"[^"]*"/, "\"...\"", step); gsub(/[0-9]+(\.[0-9]+)?/, "#", step)
      step = substr(step, 1, 90); last = now
      next
    }
    /^Test Case .* (passed|failed) \(/ { step = ""; print "TIME " $0 }
    END { for (step in total) printf "STEP %8.1f s in %5d times: %s\n", total[step], times[step], step }
  ' "$log" | sort -k1,1r -k2,2nr | sed -n 1,60p
  echo "::endgroup::"
done
