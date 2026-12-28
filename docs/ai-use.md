# AI Use and Audit Disclosure

Chairside uses 100% Google Gemini models over `generativelanguage.googleapis.com` solely in backend GitHub Actions workflows on public medical, regulatory, and nonprofit documents:

- Stage 3 triage: `gemini-3.5-flash-lite` (`max_output_tokens: 1500`, `store: false`)
- Stage 4 drafting: `gemini-helium` (`thinking_level: "low"`, `max_output_tokens: 8192`, `store: false`)
- Stage 6A isolated grounding audit: fresh `gemini-helium` (`temperature: 0.0`, `thinking_level: "low"`, `max_output_tokens: 8192`, `store: false`)
- Stage 6B isolated frontier safety audit: fresh `gemini-4-neon` (`thinking_level: "low"`, `max_output_tokens: 6144`, `store: false`, temperature omitted)
- Stage 4T reset audio: `gemini-3.8-flash-tts` (`v1beta`, `store: false`, `Vindemiatrix` default)

This is same-vendor cross-tier isolated auditing paired with the applicable subsets of our 82-rule deterministic Dart catalog (prose, numeric grounding, source verification, A2UI schema, audio, and accessibility invariants). Zero user data ever touches AI. Chairside sends `store: false` on every Gemini API call (disabling application and conversation storage), Google retains temporary Paid Tier abuse-monitoring logs for up to 55 days before automatic deletion (never used for model training), and Chairside's own Google AI Studio and Cloud project logging retention is set to the 7-day minimum with zero saved datasets.
