# Editorial Rules (82 Deterministic RuleIds)

All 82 deterministic rules live in `packages/chairside_core/lib/src/rules/findings.dart` and `rule_engine.dart`. `test/rule_coverage_test.dart` verifies every single `RuleId` has both a passing and failing test.

Groups:
1. Prefilter and Live Integrity (16)
2. Structure, A2UI Schema, and Smart Brevity Limits (13)
3. Clinical Hype, Anti-Woo, Anti-Toxic-Positivity, and House Style (26)
4. Statistical, Clinical, Eligibility, and Quote Grounding (14)
5. Audio, Haptics, Scoring, and Assembly (13)

`BoundaryScript` body and hint text are exempt from woo and cure keyword bans so scripts deflecting relatives do not self-flag.
