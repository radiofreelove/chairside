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
while IFS= read -r words; do
  if grep -rqF -- "$words" "$app"; then refuse "The app holds this from the samples: $words"; fi
done < <(jq -r '
  (.trusted_keys[]),
  (.envelopes.first.payload | @base64d | fromjson | .stories[].headline)' "$vectors")

# Code from outside.
if [ -d "$app/Frameworks" ]; then refuse "The app brings a framework of its own."; fi
while IFS= read -r library; do
  case "$library" in
    /System/Library/* | /usr/lib/*) ;;
    *) refuse "The app needs $library." ;;
  esac
done < <(otool -L "$app/Chairside" | tail -n +2 | awk '{print $1}')

# Calls that could tell one device from another. Apple wants a reason for each
# kind in the privacy file, and the file names only the store for settings:
# https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
calls='_[fl]?stat(at|fs|vfs)?|_f?getattrlist(at|bulk)?|_mach_absolute_time'
names='(creation|modification)date|volume(available|total)capacity|filesystem(free)?size'
names="$names|systemuptime|activeinputmodes"
while IFS= read -r call; do
  refuse "The app uses $call without a reason in its privacy file."
done < <({
  nm -u "$app/Chairside" | tr -d ' ' | grep -Ei "^($calls)(\\\$INODE64)?\$|$names" || true
  strings -a "$app/Chairside" | grep -xEi "[a-z]*($names)[a-z]*" || true
} | sort -u)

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
