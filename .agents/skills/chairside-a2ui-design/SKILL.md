---
name: chairside-a2ui-design
description: Safe workflow for evolving Chairside design tokens and the A2UI v1.0 component catalog.
---
# Chairside A2UI Design Skill

1. Keep `config/chairside_a2ui_catalog.json` valid under `a2ui_core: ^0.12.0` (`protocolVersion: "1.0"`).
2. Verify all 4 palettes in `config/design_tokens.json` pass pure-white/black exclusion, anti-hospital-blue surface ceiling (`b <= max(r, g) + 0.08`), and WCAG 2.2 AAA primary text (`>= 7.0:1`).
3. Maintain identical surface rendering in `apps/chairside_site` (zero JS, zero inline style) and `apps/chairside_app` (`cupertino_ui`, 3.1x text scale).
4. Run `./tool/check_all.sh`.
