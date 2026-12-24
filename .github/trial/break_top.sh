#!/bin/bash
# TRIAL: breaks the room below the buttons of a window.
#   break_top.sh 1|2|3
set -euo pipefail
cd "$(dirname "$0")/../../ios/Chairside/Views"
git checkout -q -- Room.swift
before=$(shasum Room.swift)
case "$1" in
  # As it was: the larger of the two heights, not their sum.
  1) perl -0pi -e 's/top: Double\(insets\.top \+ \(meetsButtons \? windowButtons\.height : 0\)\)/top: max(Double(insets.top), meetsButtons ? Double(windowButtons.height) : 0)/' Room.swift ;;
  # No room for the buttons at all.
  2) perl -0pi -e 's/let meetsButtons =\n[^\n]*/let meetsButtons = false/' Room.swift ;;
  # Room for the buttons even where no words are near them.
  3) perl -0pi -e 's/let meetsButtons =\n[^\n]*/let meetsButtons = windowButtons.height > 0/' Room.swift ;;
esac
[ "$before" != "$(shasum Room.swift)" ] || { echo "Nothing changed"; exit 1; }
git diff Room.swift
