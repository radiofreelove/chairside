#!/bin/bash
# Waits until GitHub has read everything that a step has printed. Call it at the
# end of a step whose output matters.
#
# A busy Mac hands over about ten lines a second (seen 2026-12-23), and five
# seconds after a step has ended GitHub drops the rest (`ProcessInvoker.cs` in
# https://github.com/actions/runner). The pipe between the two holds 64 KB. This
# empty line is longer, so it fits only when all lines before it are gone.
set -euo pipefail

printf '%70000s\n' ''
