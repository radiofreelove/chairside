# Chairside

Chairside is an independent, evidence-grounded iOS, iPadOS, and zero-JavaScript web companion built for adults in cancer treatment and the partners, spouses, family members, and caregivers sitting beside them.

## Three Public Surfaces

- Zero-JavaScript static site (`https://readchairside.com`, preview `https://preview.readchairside.com`) built with Jaspr 0.23.5 and strict `script-src 'none'`.
- Ed25519-signed static edition and SHA-256-addressed mono `.m4a` reset tracks (`https://readchairside.com/edition/v1/latest.json` and `https://readchairside.com/audio/v1/`).
- Universal iOS and iPadOS app (`com.readchairside.app`, iOS 17.0+, US App Store only) built with Flutter 3.50, `cupertino_ui`, and zero third-party native iOS plugins.

## Dedication

For Amanda, and for everyone in both chairs.

Chairside was made first for Amanda, with deep love, admiration, and steady company through every early clinic morning, every long wait between scans, and every ordinary evening reclaimed at home.

It is dedicated as well to everyone moving through cancer treatment right now, and to the partners, spouses, family members, and friends sitting in the chair beside them: reading late to make sense of unfamiliar terms, keeping track of questions for the care team, fielding texts, protecting rest, and holding onto the humor and everyday life that still belong to you. You deserve clear facts without hype, practical help without runaround, and a quiet tool that respects how much you are already carrying.

## 30-Second Linux Self-Verify

```sh
flutter pub get
./tool/check_all.sh
```

## Documentation and Disclosures

- Full reference index: [docs/README.md](docs/README.md)
- AI use, `store: false`, 55-day Google Paid Tier abuse-monitoring logs, and 7-day Google AI Studio and Cloud project logging minimum: [docs/ai-use.md](docs/ai-use.md)
- Verify a signed edition with OpenSSL 3: [docs/verify-an-edition.md](docs/verify-an-edition.md)
- Privacy invariants and zero tracking: [docs/privacy-and-security.md](docs/privacy-and-security.md)
- Urgent support: call 911 immediately for life-threatening emergencies; call or text 988 (24/7) for crisis support; call the Cancer Support Helpline at 888-793-9355 (Monday through Thursday 9 a.m. to 7 p.m. ET, Friday 9 a.m. to 6 p.m. ET, closed weekends and holidays).
