#!/usr/bin/env python3
"""Restore Chairside binary files from the archive pack in binaries/.

The Muse GitHub upload route carries UTF-8 text files only, so the
repository stores every binary file (fonts, mockup PNGs, app icons) as
one tar archive encoded in base64 and split into text parts under
binaries/. binaries/manifest.json lists the parts in order and records
the size and SHA-256 of every original file.

Run this script once after cloning from GitHub:

    python3 tools/restore_binaries.py

It joins the parts, decodes the archive, writes each binary back to its
original path, and verifies size and SHA-256 for every file.
"""

import base64
import hashlib
import io
import json
import os
import sys
import tarfile


def main() -> int:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(root, "binaries", "manifest.json"),
              encoding="utf-8") as handle:
        manifest = json.load(handle)

    encoded = ""
    for part in manifest["parts"]:
        with open(os.path.join(root, part), encoding="ascii") as handle:
            encoded += handle.read()
    archive_bytes = base64.b64decode(encoded)

    restored = 0
    with tarfile.open(fileobj=io.BytesIO(archive_bytes), mode="r") as tar:
        for member in tar.getmembers():
            data = tar.extractfile(member).read()
            record = manifest["files"][member.name]
            digest = hashlib.sha256(data).hexdigest()
            if len(data) != record["size"] or digest != record["sha256"]:
                print(f"VERIFY FAILED: {member.name}")
                return 1
            target = os.path.join(root, member.name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with open(target, "wb") as handle:
                handle.write(data)
            restored += 1
            print(f"restored {member.name} ({len(data)} bytes)")

    print(f"Done. Restored and verified {restored} binary files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
