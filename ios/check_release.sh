#!/bin/bash
# Looks inside a finished app and refuses it when it holds something that must
# never reach a reader: test code, a sample story, the public test key, or
# anything from outside Apple's own frameworks.
#
#   ios/check_release.sh PATH/TO/Chairside.app
set -euo pipefail

app=${1:?Name the app to look at.}
vectors="$(dirname "$0")/../test_vectors/edition_retracted.json"
problems=0

refuse() {
  echo "::error::$1"
  problems=$((problems + 1))
}

[ -d "$app" ] || { echo "There is no app at $app." >&2; exit 64; }

# Test code and samples.
if grep -rqF "CHAIRSIDE_TEST" "$app"; then refuse "The app holds test code."; fi
samples=$(jq -r '
  (.trusted_keys[]),
  (.envelopes.first.payload | @base64d | fromjson | .stories[].headline)' "$vectors")
if [ -z "$samples" ]; then
  echo "No sample strings found in $vectors." >&2
  exit 1
fi
while IFS= read -r words; do
  [ -n "$words" ] || continue
  if grep -rqF -- "$words" "$app"; then refuse "The app holds this from the samples: $words"; fi
done <<<"$samples"

# Code from outside.
if [ -d "$app/Frameworks" ]; then refuse "The app brings a framework of its own."; fi
otool_output=$(otool -L "$app/Chairside")
libraries=$(printf '%s\n' "$otool_output" | tail -n +2 | awk 'NF {print $1}')
if [ -z "$libraries" ]; then
  echo "No linked libraries found for $app/Chairside." >&2
  exit 1
fi
while IFS= read -r library; do
  case "$library" in
    /System/Library/* | /usr/lib/*) ;;
    *) refuse "The app needs $library." ;;
  esac
done <<<"$libraries"

# Calls that could tell one device from another. Apple wants a reason for each
# kind in the privacy file, and the file names only the store for settings:
# https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
calls='_[fl]?stat(at|fs|vfs)?|_f?getattrlist(at|bulk)?|_mach_absolute_time'
names='(creation|modification)date|volume(available|total)capacity|filesystem(free)?size'
names="$names|systemuptime|activeinputmodes"
nm_output=$(nm -u "$app/Chairside" | tr -d ' ')
strings_output=$(strings -a "$app/Chairside")

nm_status=0
nm_matches=$(grep -Ei "^($calls)(\\\$INODE64)?\$|$names" <<<"$nm_output") || nm_status=$?
if [ "$nm_status" -gt 1 ]; then
  echo "Failed to inspect symbols from $app/Chairside." >&2
  exit "$nm_status"
fi

strings_status=0
strings_matches=$(grep -xEi "[a-z]*($names)[a-z]*" <<<"$strings_output") || strings_status=$?
if [ "$strings_status" -gt 1 ]; then
  echo "Failed to inspect strings from $app/Chairside." >&2
  exit "$strings_status"
fi

matched_calls=$(
  {
    if [ -n "$nm_matches" ]; then printf '%s\n' "$nm_matches"; fi
    if [ -n "$strings_matches" ]; then printf '%s\n' "$strings_matches"; fi
  } | sort -u
)
if [ -n "$matched_calls" ]; then
  while IFS= read -r call; do
    refuse "The app uses $call without a reason in its privacy file."
  done <<<"$matched_calls"
fi

# What the app tells Apple about itself.
expected='{"NSPrivacyAccessedAPITypes":[{"NSPrivacyAccessedAPIType":"NSPrivacyAccessedAPICategoryUserDefaults","NSPrivacyAccessedAPITypeReasons":["CA92.1"]}],"NSPrivacyCollectedDataTypes":[],"NSPrivacyTracking":false,"NSPrivacyTrackingDomains":[]}'
privacy=$(plutil -convert json -o - "$app/PrivacyInfo.xcprivacy" | jq -cS .)
if [ "$privacy" != "$expected" ]; then refuse "The privacy file is not the expected one: $privacy"; fi
info=$(plutil -convert json -o - "$app/Info.plist")
if ! jq -e '.ITSAppUsesNonExemptEncryption == false' <<<"$info" >/dev/null; then
  refuse "The app does not say that it uses no special encryption."
fi
if jq -e 'keys | any(endswith("UsageDescription"))' <<<"$info" >/dev/null; then
  refuse "The app asks for a permission."
fi

jq -r '"\(.CFBundleIdentifier) \(.CFBundleShortVersionString) (\(.CFBundleVersion)), iOS \(.MinimumOSVersion) or later"' <<<"$info"
echo "$(($(du -sk "$app" | cut -f1) / 1024)) MB, $problems problems"
[ "$problems" = 0 ]
