#!/bin/bash
# TRIAL: brings back the four mistakes that the second review found.
set -euo pipefail
cd "$(dirname "$0")/../../ios/Chairside/Tests"
once() {
  local before
  before=$(shasum "$1")
  perl -0pi -e "$2" "$1"
  [ "$before" != "$(shasum "$1")" ] || { echo "Nothing changed in $1 by $2"; exit 1; }
}
# A long text could count by its hidden side, and past the edge of the screen.
once AuditedScreen.swift \
  's/var open = frame\.intersection\(CGRect\(origin: \.zero, size: picture\.size\)\)/var open = frame/'
# The palest part of a filled button was its own round corner.
once AuditedScreen.swift 's/isControl \? open\.intersection\(inside\(frame\)\) : open/open/'
once AuditedScreen.swift 's/of: picture\)\?\.lowerBound/of: picture)?.upperBound/'
# The buttons "Comfort" and "Visit prep" passed as titles.
once AuditedScreen.swift 's/hasSheet && sheetTitles/sheetTitles/'
# Shades were rounded to steps of eight.
once MeasuredContrast.swift \
  's/let middle = \(sums &\+ count \/ 2\) \/ count/let middle = ((sums &+ count \/ 2) \/ count) \/ 8 &* 8 &+ 4/'
