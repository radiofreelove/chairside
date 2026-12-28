# Rules explained

Chairside partitions its 82 deterministic rules across the pipeline stages where each check applies: Stage 2 source prefiltering (URL safety, freshness, trial status), Stage 5 draft checks (prose, punctuation, readability, numeric grounding with unit and decimal normalization), Stage 6A/6B fail-closed auditor gates (verbatim quotes and integer quality floors), A2UI schema validation, audio/haptic bounds, and repository/UI parity checks.

Live verification examples checked automatically by `chairside_engine check` Check #4:

<!-- chairside-pass: Phase 3 trial reported longer scan stability compared with standard care. -->
<!-- chairside-fail: A miracle cure for every patient. -->
