#!/bin/bash
# TRIAL: makes the judge blind (1), and then lets a line of the app stay small (2).
set -euo pipefail
cd "$(dirname "$0")/../../ios/Chairside"
once() {
  local before
  before=$(shasum "$1")
  perl -0pi -e "$2" "$1"
  [ "$before" != "$(shasum "$1")" ] || { echo "Nothing changed in $1 by $2"; exit 1; }
}
case "$1" in
  1)
    once Tests/AuditedScreen.swift 's/largest >= standard \* 1\.25/largest >= standard * 0/'
    once Tests/AuditedScreen.swift 's/let words = fillsAControl\(frame\) \? /let words = false ? /'
    ;;
  2)
    once Tests/AuditedScreen.swift 's/largest >= standard \* 0/largest >= standard * 1.25/'
    once Tests/AuditedScreen.swift 's/let words = false \? /let words = fillsAControl(frame) ? /'
    once Views/StoryView.swift \
      's/WholeWords\(story\.badgeLine, ChairsideType\.badge, \.secondary, room: theme\.textWidth\)/Words(story.badgeLine, ChairsideType.badge, .secondary, points: 13)/'
    ;;
esac
