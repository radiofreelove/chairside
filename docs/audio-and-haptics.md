# Audio and Haptics

All 12 resets in `config/resets_seed.json` cite 7 Crossref-verified DOIs and bound `CoreHaptics` cycles (`3..24`), segment durations (`500..12000 ms`), intensity (`200..850`), and total duration drift (`<= 25s`).

Spoken tracks synthesize via `gemini-3.8-flash-tts` (`v1beta`, `Vindemiatrix` fallback) and normalize with `ffmpeg` (`loudnorm=I=-16:TP=-1.5:LRA=11`, mono 24 kHz AAC 48 kbps `.m4a`, `<= 1.5 MB`, `<= 320s`) named `<clip_id>.<sha256_12>.m4a`.
