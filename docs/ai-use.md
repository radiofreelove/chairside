# AI Use and Audit Disclosure

Chairside uses 100% Google Gemini models over `generativelanguage.googleapis.com` solely in backend GitHub Actions workflows on public medical, regulatory, and nonprofit documents:

- Stage 3 triage: `gemini-3.5-flash-lite` (`store: false`)
- Stage 4 drafting: `gemini-helium` (`thinking_level: "medium"`, `store: false`)
- Stage 6A isolated grounding audit: fresh `gemini-helium` (`temperature: 0.0`, `store: false`)
- Stage 6B isolated frontier safety audit: fresh `gemini-4-neon` (`temperature: 0.0`, `thinking_level: "high"`, `store: false`)
- Stage 4T reset audio: `gemini-3.8-flash-tts` (`v1beta`, `store: false`, `Vindemiatrix` fallback)

This is same-vendor cross-tier isolated auditing paired with 82 deterministic Dart rules. Zero user data ever touches AI. Paid-Tier Google AI Studio retains operational abuse-monitoring logs of those public-source backend prompts for a 7-day minimum window (configurable up to 55 days in AI Studio settings, never used for model training).
