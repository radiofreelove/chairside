#!/bin/bash
# Takes the pictures out of a test result and names them after what they show.
#
#   ios/collect_pictures.sh RESULT.xcresult FOLDER
#
# It also prints small copies into the log, for an agent whose network does not
# reach the place where GitHub keeps files. Each copy is base64 between a line
# "PICTURE name" and a line "END".
set -euo pipefail

result=${1:?Name the test result.}
folder=${2:?Name the folder for the pictures.}
[ -d "$result" ] || { echo "There is no result at $result."; exit 0; }

exported=$(mktemp -d)
small=$(mktemp -d)
xcrun xcresulttool export attachments --path "$result" --output-path "$exported"
mkdir -p "$folder"

echo "::group::Small copies of the pictures from $result"
jq -r '
  .[] | .testIdentifier as $test | .attachments[]
  | [$test, .exportedFileName, .suggestedHumanReadableName] | @tsv' "$exported/manifest.json" \
  | while IFS=$'\t' read -r test file name; do
    case "$file" in
      *.png | *.jpg | *.jpeg | *.heic) ;;
      *) continue ;;
    esac
    # "Suite/testName()" and "What it shows_0_UUID.png" become one short name.
    test=${test##*/}
    kind=${file##*.}
    name=$(sed -E 's/(_[0-9]+_[0-9A-F-]{36})?\.[a-z]+$//' <<<"$name")
    target="$folder/${test%%(*} - $name.$kind"
    [ ! -e "$target" ] || target="$folder/${test%%(*} - $name ${file%%.*}.$kind"
    cp "$exported/$file" "$target"
    copy="$small/copy.jpg"
    # Colors can only be measured on a picture that nobody has made smaller.
    if [[ "$name" == Complaint* && $(wc -c <"$target") -lt 40000 ]]; then
      copy=$target
    else
      sips -s format jpeg -s formatOptions 40 -Z 900 "$target" --out "$copy" >/dev/null
    fi
    echo "PICTURE ${target#"$folder"/}"
    base64 -i "$copy" | fold -w 4000
    echo
    echo "END"
  done
echo "::endgroup::"
shopt -s nullglob
pictures=("$folder"/*)
echo "Pictures: ${#pictures[@]}"
