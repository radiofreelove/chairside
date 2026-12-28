# Spending Caps and Integer Budget Ledger

Four layers guard Gemini spend using zero-float integer `micro_usd` math (`config/ai_models.json` and `SpendCalculator`):

- Per-call caps: USD 0.05 triage, USD 0.075 draft text, USD 0.12 auditor, USD 0.15 TTS.
- Daily cap: USD 0.75 steady-state (USD 1.50 bootstrap day for initial audio; `spend-report --enforce-caps` applies `1500000 micro_usd` when `tts_voice` calls occurred on the current UTC day and the configured daily cap is at least `750000 micro_usd`).
- Monthly warn: USD 12.00; monthly hard stop: USD 15.00.
- AI Studio prepay project cap: USD 20.00/month with Auto-Reload off.

`SpendBudgetGuard` reserves worst-case cost atomically inside D1 via a single conditional `INSERT ... SELECT ... WHERE ... RETURNING id` (`status = 'reserved'`) before each HTTP call and reconciles downward on HTTP 200 (retaining the worst-case reservation if `usage` is missing or reports zero tokens). If D1 is unreachable, 0 Gemini calls are sent. TTS uses post-January-1-2027 standard rates (USD 1.00/1M text in, USD 18.00/1M audio out, using reported output tokens when present or the 25 tok/sec duration ceiling otherwise) from Day 1.
