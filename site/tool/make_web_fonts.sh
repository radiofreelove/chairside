#!/usr/bin/env bash
# Makes the website's WOFF2 fonts from the bundled TTF files in assets/fonts.
#
# The output is a Latin subset of each variable font, compressed as WOFF2,
# with every variation axis kept. Run from the repository root after changing
# a source font, then update the checksums in assets/fonts/fonts.json:
#
#   python3 -m pip install 'fonttools[woff]==4.69.1'
#   bash site/tool/make_web_fonts.sh
#   sha256sum site/web/fonts/*.woff2
set -euo pipefail

# Google Fonts' "latin" range, plus the arrows and math signs it includes.
unicodes="U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD"

subset() {
  pyftsubset "$1" \
    --unicodes="$unicodes" \
    --layout-features='*' \
    --flavor=woff2 \
    --no-hinting \
    --desubroutinize \
    --output-file="$2"
}

mkdir -p site/web/fonts
subset assets/fonts/source-serif-4/SourceSerif4-Variable.ttf site/web/fonts/source-serif-4-latin.woff2
subset assets/fonts/atkinson-hyperlegible-next/AtkinsonHyperlegibleNext-Variable.ttf site/web/fonts/atkinson-hyperlegible-next-latin.woff2
subset assets/fonts/atkinson-hyperlegible-mono/AtkinsonHyperlegibleMono-Variable.ttf site/web/fonts/atkinson-hyperlegible-mono-latin.woff2
