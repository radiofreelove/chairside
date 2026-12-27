# Contributing to Chairside

Thank you for helping keep Chairside calm, accurate, accessible, and honest.

## Pull Request Checklist

1. Work on a feature branch targeting `main` (linear history, no force-pushes).
2. Run `./tool/check_all.sh` locally on Linux and confirm zero errors, zero warnings, and zero infos.
3. Add both a passing and failing unit test in `packages/chairside_core/test/rule_coverage_test.dart` for any new or modified `RuleId`.
4. Leave `apps/chairside_app/ios/**` frozen unless explicitly owner-approved; update `config/ios_host_lock.json` only alongside approved host edits.
5. Follow house style: straight ASCII quotes, standard hyphens, zero exclamation marks in prose or UI copy, zero emoji, and clear plain language.
