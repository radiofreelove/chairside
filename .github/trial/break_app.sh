#!/bin/bash
# TRIAL: breaks the app in the ways that its newest tests have to notice.
#   break_app.sh 1|2
set -euo pipefail
cd "$(dirname "$0")/../../ios/Chairside/Views"
once() {
  local before
  before=$(shasum "$1")
  perl -0pi -e "$2" "$1"
  [ "$before" != "$(shasum "$1")" ] || { echo "Nothing changed in $1 by $2"; exit 1; }
}
git checkout -q -- Room.swift
case "$1" in
  1)
    # Sheets forgot the text size of the device.
    once Room.swift 's/    theme\.scale = scale\n//'
    # A sheet of an iPad counted as covered by a keyboard.
    once Room.swift 's/if hasKeyboard, let openSize,/if let openSize,/'
    ;;
  2)
    # A turned device looked like one with a keyboard.
    once Room.swift 's/, openSize\.width == size\.width \{/ {/'
    # Every keyboard counted, even one that covers nothing.
    once Room.swift 's/isTyping: covered > 1/isTyping: hasKeyboard/'
    # The page shrank by the height of the keyboard.
    once Room.swift 's/max\(0, Double\(insets\.bottom\) - covered\)/Double(insets.bottom)/'
    ;;
esac
