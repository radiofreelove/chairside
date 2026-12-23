#!/bin/bash
# Says why the app stopped, for every crash in a simulator of this machine.
#
#   ios/report_crashes.sh
#
# macOS writes a long report about each crash. What helps is the reason and the
# calls that led to it.
set -euo pipefail

# A machine on which nothing has crashed does not have the folder yet.
folder="$HOME/Library/Logs/DiagnosticReports"
reports=$([ ! -d "$folder" ] || find "$folder" -name 'Chairside*.ips' | sort)
[ -n "$reports" ] || { echo "No crash."; exit 0; }

while IFS= read -r report; do
  echo "::group::$(basename "$report")"
  # The first line only describes the file.
  tail -n +2 "$report" | jq -r '
    .usedImages as $images
    | def calls: .[:45][]
        | "  \($images[.imageIndex].name // "?")  \(.symbol // "?")  \(.sourceFile // "") \(.sourceLine // "")";
      "\(.procName) at \(.captureTime)",
      "Exception: \(.exception | tojson)",
      "Ended by: \(.termination | tojson)",
      "Said: \(.asi | tojson)",
      "Raised by:", ((.lastExceptionBacktrace // []) | calls),
      "Stopped in:", (.threads[.faultingThread // 0].frames | calls)'
  echo "::endgroup::"
done <<<"$reports"
