---
name: chairside-rule-tuning
description: Test-driven workflow for tuning deterministic clinical, statistical, and anti-woo rules.
---
# Chairside Rule Tuning Skill

1. Edit `packages/chairside_core/lib/src/rules/rule_engine.dart` only after adding both a passing and failing assertion in `packages/chairside_core/test/rule_coverage_test.dart`.
2. Preserve `RuleId.values.length == 82` unless deliberately expanding the catalog across docs, wiki, and tests.
3. Keep `BoundaryScript` body and hint text exempt from woo and cure keyword bans so scripts deflecting relatives do not self-flag.
4. Verify with `dart test packages/chairside_core` and `dart run chairside_engine check`.
