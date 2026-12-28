# Gemini pipeline and auditing

Triage uses `gemini-3.5-flash-lite`, drafting uses `gemini-helium`, and isolated fail-closed verification pairs `gemini-helium` 6A (verbatim quotes required) with `gemini-4-neon` 6B (`thinking_level: "high"`, `max_output_tokens: 6144`, temperature omitted). All prompts treat source text strictly as untrusted data and send `store: false`; Google retains temporary Paid Tier abuse-monitoring logs up to 55 days, and Chairside's Google AI Studio and Cloud project logging retention stays at 7 days.
