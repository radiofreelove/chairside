## What this changes

<!-- One or two plain sentences. -->

## Why

<!-- Problem, phase gate, or issue link this addresses. -->

## Verification checklist

- [ ] `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos`, `dart doc --validate-links`, `dart test`, `dart run chairside_engine codegen --check`, and `dart run chairside_engine check` pass locally
- [ ] Every changed or added editorial rule has both a passing and a failing test case (bug fixes start with a failing test)
- [ ] Documentation updated in the same change (`docs/` linked from `docs/README.md`, `wiki/` updated if user-facing, ADR added in `docs/decisions/` if architectural)
- [ ] Zero secrets, signing keys, drafts, unpublished copyrighted abstracts, or reader data committed
- [ ] Gemini safety: `"store": false`, `x-goog-api-key` header (no URL `?key=`), `max_output_tokens`, and integer `micro_usd` `SpendBudgetGuard` remain intact
- [ ] Client privacy: zero client-side Google/Firebase/analytics/tracking/third-party Swift SDKs; iOS app still makes only one anonymous cookieless GET for `/edition/v1/latest.json`
- [ ] Accessibility & design: 4 adaptive palettes, blue ceiling, WCAG contrast floors, 48/52/56 pt targets, Reduce Motion/Transparency, and 3.1x scaling still hold (if UI changed)
- [ ] Editorial integrity: 57 `RuleId` checks, Axios/Vox limits, 3-vendor audit independence, and fail-closed thresholds still hold (if pipeline, rules, prompts, or copy changed)

## Human owner action needed

<!-- One-time secrets, audit sign-off, destructive delete, or Apple steps. Write "None" if nothing. -->
