# Human Exceptions

Manual overrides execute solely via `editorial-override.yml` from `main` using four bounded actions: `retract-story`, `correct-story`, `retire-lifeline`, and `publish-edition`. Every override appends a plain-language record to `corrections_ledger` and `config/corrections.json`.
