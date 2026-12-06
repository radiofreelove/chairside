Chairside binary pack
=====================

This folder holds every binary file in the repository (the bundled
fonts, the mockup PNGs in docs/mockups, and the platform app icons) as
one tar archive encoded in base64 and split into text parts named
archive.b64.part00 and upward. manifest.json lists the parts in order
and records the size and SHA-256 of every original file.

Why this pack exists: the Muse GitHub upload route carries UTF-8
text files only. The pack keeps the GitHub copy complete. Run
tools/restore_binaries.py once after cloning and it recreates and
verifies every binary at its original path.

A normal git clone from a full git client does not need this pack,
because the binaries also live in the local repository history.
