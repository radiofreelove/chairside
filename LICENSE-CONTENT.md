# Content & Editorial Copy License (Clean Code vs. Content Boundary)

Chairside strictly separates **software source code** (MIT License) from **original editorial prose and documentation** (Creative Commons Attribution 4.0 International License) to avoid overlapping dual-license ambiguity.

## 1. Software Source Code & Configuration — MIT License Only

All executable source code, scripts, styles, prompts-in-code, SQL schemas, and build/CI definitions in this repository are licensed **strictly and exclusively under the MIT License** in [`LICENSE`](LICENSE) (NOT under CC BY 4.0):

- Dart/Flutter application code (`app/lib/`, `app/test/`, `app/android/`, `app/ios/`)
- TypeScript Edge Functions, validators, and structured prompt modules (`supabase/functions/`, including `_shared/post_validator.ts` and `_shared/science_editor_prompt.ts`)
- PostgreSQL database migrations, RLS policies, and seed scripts (`supabase/migrations/`, `supabase/seed/`)
- Editorial workbench code and stylesheets (`admin/app.js`, `admin/styles.css`, `admin/index.html`)
- Public website stylesheet, headers, and build/CI scripts (`site/styles.css`, `site/_headers`, `site/robots.txt`, `tools/`, `.github/workflows/`)

Bundled fonts and third-party packages remain governed by their own licenses documented in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`app/assets/fonts/OFL.txt`](app/assets/fonts/OFL.txt).

---

## 2. Original Editorial Prose & Documentation — CC BY 4.0

Original human-authored editorial copy and documentation written for Chairside are licensed under the **Creative Commons Attribution 4.0 International License (CC BY 4.0)**:

- Original plain-English clinical summary prose in `app/assets/mock/sample_edition.json` and published story summaries authored for Chairside
- Informational prose on public web pages (`site/index.html`, `site/privacy.html`, `site/editorial-standards.html`)
- Project documentation, editorial rubrics, and compliance guides (`README.md`, `CHARTER.md`, `AGENTS.md`, `AUDIT_MANIFEST.md`, `docs/`)

Full license text: https://creativecommons.org/licenses/by/4.0/legalcode

### Attribution and Integrity Requirements

You may share, adapt, and build upon Chairside's CC BY 4.0 editorial prose and documentation provided that you:

1. Attribute Chairside (`https://readchairside.com`) and indicate whether changes were made.
2. Preserve factual primary regulatory, trial-registry, and peer-reviewed source citations (`primary_source_url`, DOI, PMID, or NCT identifier).
3. Do not imply medical endorsement by Chairside or The Editor, and preserve the verbatim disclaimer when republishing summaries: `"Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition."`

---

## 3. Public-Domain Records & Third-Party Publisher Boundaries

1. **U.S. Federal Government Records (`17 U.S.C. § 105`):** Underlying U.S. federal regulatory notices, drug approvals/labels, trial registry records, and cancer information published by the U.S. Food and Drug Administration (FDA), openFDA, ClinicalTrials.gov, and the National Cancer Institute (NCI) are works of the United States government and remain in the public domain. Chairside is independent and not affiliated with or endorsed by FDA, NIH/NCI, EMA, MHRA, or Health Canada.
2. **Peer-Reviewed Citation Metadata vs. Publisher-Copyrighted Text:** Factual bibliographic identifiers and metadata (article titles, publication dates, journal names, DOIs, PMIDs, NCT identifiers, and primary-source HTTPS links) are not claimed under CC BY 4.0. Underlying journal articles, publisher abstracts, and society updates (indexed via PubMed, Europe PMC, Cochrane Database of Systematic Reviews, Crossref, ESMO, and MASCC) remain subject to the copyrights and license terms of their respective publishers and authors. Chairside links directly to primary sources rather than redistributing publisher-owned full texts, and purges temporary non-public-domain raw abstract text within 14 days after editorial decision.
