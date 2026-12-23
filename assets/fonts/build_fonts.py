#!/usr/bin/env python3
"""Builds the three bundled fonts from their open-licensed sources.

The build limits each variable font to the weights in use, keeps Latin letters
and a few clinical symbols, and gives the result a new name. Two of the three
licenses reserve the original name, so a changed copy may not carry it.

The output is the same to the byte on every run with the pinned tools:

    pip install fonttools==4.69.1 brotli==1.2.1
    python3 assets/fonts/build_fonts.py <folder with the three source files>

The folder holds the source files under the names in SOURCES. The script stops
if a source does not match the SHA-256 in fonts.json, then writes the TTF and
WOFF2 files and updates their sizes and digests in fonts.json.
"""

import hashlib
import io
import json
import pathlib
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

HERE = pathlib.Path(__file__).resolve().parent
RECORD = HERE / "fonts.json"

SOURCES = {
    "display": ("piazzolla-latin-opsz-normal.woff2", {"opsz": 28, "wght": (400, 700)}),
    "body": ("IBM Plex Sans Var-Roman.ttf", {"wdth": 100, "wght": (400, 700)}),
    "mono": ("RedHatMono-VF.ttf", {"wght": (400, 700)}),
}

# The room above and below the baseline, in thousandths of the size, for a font
# whose source keeps lines further apart than the design does. SwiftUI can add
# space between two lines and never take it away. Accents still fit.
ROOM = {"display": (905, -235)}

CHARACTERS = [
    *range(0x20, 0x7F),  # Basic Latin
    *range(0xA0, 0x180),  # Latin-1 Supplement and Latin Extended-A
    *(0x192, 0x218, 0x219, 0x21A, 0x21B, 0x2C6, 0x2DA, 0x2DC),
    *range(0x2010, 0x2016),
    *(0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2020, 0x2022, 0x2026),
    *(0x2030, 0x2032, 0x2033, 0x2039, 0x203A, 0x2044, 0x20AC, 0x2122),
    *(0x2190, 0x2191, 0x2192, 0x2193, 0x2212, 0x2248, 0x2260, 0x2264, 0x2265),
    *(0x3B1, 0x3B2, 0x3B3, 0x3B4, 0x3BA, 0x3BB, 0x3BC),  # Greek in trial names
]

FEATURES = (
    "kern liga calt ccmp locl mark mkmk lnum tnum onum pnum zero case ss01 ss02 "
    "frac sups"
).split()


def digest(data):
    return hashlib.sha256(data).hexdigest()


def reopen(font):
    buffer = io.BytesIO()
    font.save(buffer)
    buffer.seek(0)
    return TTFont(buffer, recalcTimestamp=False)


def rename(font, family):
    """Replaces every name with the new family, keeping the copyright."""
    table = font["name"]
    post_script = family["family"].replace(" ", "")
    names = {
        0: table.getDebugName(0),
        1: family["family"],
        2: "Regular",
        3: f"1.0;{post_script}-Regular",
        4: f"{family['family']} Regular",
        5: "Version 1.000",
        6: f"{post_script}-Regular",
        10: f"A Latin subset of {family['derived_from']}, renamed as its "
        "license requires for modified versions.",
        13: "This Font Software is licensed under the SIL Open Font License, "
        "Version 1.1.",
        14: "https://openfontlicense.org",
        16: family["family"],
        25: post_script,
    }
    linked = {axis.axisNameID for axis in font["fvar"].axes}
    if "STAT" in font:
        stat = font["STAT"].table
        if stat.DesignAxisRecord:
            linked |= {axis.AxisNameID for axis in stat.DesignAxisRecord.Axis}
        if stat.AxisValueArray:
            linked |= {value.ValueNameID for value in stat.AxisValueArray.AxisValue}
        if getattr(stat, "ElidedFallbackNameID", None):
            linked.add(stat.ElidedFallbackNameID)
    names.update({i: table.getDebugName(i) for i in linked if i > 25})
    for record in list(table.names):
        table.removeNames(nameID=record.nameID)
    for name_id, value in names.items():
        table.setName(value, name_id, 3, 1, 0x409)
    font["fvar"].instances = []


def build(family, source_folder):
    file_name, limits = SOURCES[family["id"]]
    source = (source_folder / file_name).read_bytes()
    if digest(source) != family["source_sha256"]:
        sys.exit(f"{file_name} does not match source_sha256 in fonts.json.")

    font = TTFont(io.BytesIO(source), recalcTimestamp=False)
    font.flavor = None
    axes = {axis.axisTag for axis in font["fvar"].axes}
    font = instancer.instantiateVariableFont(
        font, {tag: limit for tag, limit in limits.items() if tag in axes}
    )
    font = reopen(font)

    options = subset.Options()
    options.layout_features = FEATURES
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.hinting = False
    options.recalc_timestamp = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=CHARACTERS)
    subsetter.subset(font)

    if family["id"] in ROOM:
        hhea, typo = font["hhea"], font["OS/2"]
        hhea.ascent, hhea.descent = ROOM[family["id"]]
        typo.sTypoAscender, typo.sTypoDescender = ROOM[family["id"]]
        hhea.lineGap = typo.sTypoLineGap = 0

    rename(font, family)
    font["head"].modified = font["head"].created

    for entry in family["files"]:
        path = HERE / entry["path"]
        if path.suffix == ".woff2":
            font = TTFont(HERE / family["files"][0]["path"], recalcTimestamp=False)
            font.flavor = "woff2"
        font.save(path)
        data = path.read_bytes()
        entry["bytes"], entry["sha256"] = len(data), digest(data)
        print(f"{entry['path']}: {len(data)} bytes, {entry['sha256']}")


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    record = json.loads(RECORD.read_text())
    for family in record["families"]:
        build(family, pathlib.Path(sys.argv[1]))
    RECORD.write_text(json.dumps(record, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
