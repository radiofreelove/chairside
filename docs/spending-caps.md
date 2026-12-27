# Spending Caps and Integer Budget Ledger

Four layers guard Gemini spend using zero-float integer `micro_usd` math (`config/ai_models.json` and `SpendCalculator`):

- Per-call caps: USD 0.05 text, USD 0.06 auditor, USD 0.15 TTS.
- Daily cap: USD 0.75 steady-state (USD 1.50 bootstrap day for initial audio).
- Monthly warn: USD 12.00; monthly hard stop: USD 15.00.
- AI Studio prepay project cap: USD 20.00/month with Auto-Reload off.

`SpendBudgetGuard` reserves worst-case cost as `status = 'reserved'` in D1 before each HTTP call and reconciles downward on HTTP 200. If D1 is unreachable, 0 Gemini calls are sent. TTS uses post-January-1-2027 standard rates (USD 1.00/1M text in, USD 18.00/1M audio out at 25 tok/sec) from Day 1.
