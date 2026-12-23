#!/bin/bash
# Makes a simulator with the newest iOS of this machine and starts it. Later
# steps find its id in SIMULATOR.
#
#   ios/start_simulator.sh "iPhone 17"
#
# On a machine that has just started, Xcode may not find the simulators that came
# with it (seen on GitHub, 2026-12-23). This one waits until iOS is there and then
# makes its own.
set -euo pipefail

device=${1:?Name the device.}

newest() {
  xcrun simctl list runtimes -j | jq -r '
    [.runtimes[] | select(.platform == "iOS" and .isAvailable)]
    | sort_by(.version | split(".") | map(tonumber)) | last | .identifier // ""'
}

for _ in {1..60}; do
  runtime=$(newest || true)
  [ -z "$runtime" ] || break
  sleep 5
done
if [ -z "$runtime" ]; then
  echo "::error::This machine has no iOS for a simulator."
  exit 1
fi

id=$(xcrun simctl create "Chairside $device" "$device" "$runtime")
echo "SIMULATOR=$id" >>"$GITHUB_ENV"
xcrun simctl boot "$id"
