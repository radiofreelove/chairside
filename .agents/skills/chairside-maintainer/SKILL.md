---
name: chairside-maintainer
description: Autonomous maintenance runbook and two-lane Stitch Loops protocol for Chairside.
---
# Chairside Maintainer Skill

1. Read `AGENTS.md` before changing any file.
2. Never schedule recursive `resume_current_conversation: true` timers.
3. Keep Stitch Loops strictly inside Lane A (Dart, A2UI, Jaspr, Flutter UI, docs, rules) with 5 to 10 orthogonal PRs per wave and zero overlapping file edits.
4. Keep `apps/chairside_app/ios/**`, `.github/workflows/**`, `config/ai_models.json`, and `config/edition_keys.json` frozen unless explicitly approved by the owner.
5. Run `./tool/check_all.sh` before every push.
