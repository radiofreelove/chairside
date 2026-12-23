#!/bin/bash
# TRIAL: breaks the room below the buttons of a window.
#   break_window.sh 1|2
set -euo pipefail
cd "$(dirname "$0")/../../ios/Chairside/Views"
git checkout -q -- Room.swift
case "$1" in
  # As before: words behind the buttons.
  1) what=false ;;
  # Room for the buttons even where no words are near them.
  2) what='windowButtons.height > 0' ;;
esac
before=$(shasum Room.swift)
WHAT=$what perl -0pi -e 's/let meetsButtons = [^\n]*/let meetsButtons = $ENV{WHAT}/' Room.swift
[ "$before" != "$(shasum Room.swift)" ] || { echo "Nothing changed"; exit 1; }
git diff Room.swift
