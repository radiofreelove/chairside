# Design System (Calm Editorial Workbench)

Four adaptive palettes in `config/design_tokens.json` (`daylight`, `evening`, `daylight_high_contrast`, `evening_high_contrast`) avoid pure `#FFFFFF`/`#000000`, enforce `b <= max(r, g) + 0.08` on all surfaces, and guarantee WCAG 2.2 AAA primary text (`>= 7.0:1`), secondary text (`>= 6.0:1`, `>= 7.0:1` HC), control border (`>= 3.0:1`), accents (`>= 4.5:1`), and CTA text (`>= 7.0:1`).

Three SIL OFL-1.1 variable fonts are bundled and SHA-256-pinned in `assets/fonts/fonts.json`: Newsreader, Plus Jakarta Sans, and JetBrains Mono.
