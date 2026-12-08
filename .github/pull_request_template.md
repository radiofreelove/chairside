## Summary

Describe what changed and why.

## Editorial, Privacy, and Accessibility Checklist

- [ ] **Primary-source and `post_validator.ts` integrity (`AGENTS.md` Section 2):** Confirmed verbatim HTTPS `primary_source_url` locking, Crossref/ClinicalTrials.gov v2 checks, code-enforced rubric thresholds, `post_validator.ts` numeric/style/absolute-risk rules, and server-side re-validation in `admin-stories`.
- [ ] **Zero-PII and "Data Not Collected" invariants (`AGENTS.md` Section 1):** Confirmed single unparameterized feed GET (zero `cancer_tag` or user tokens in URLs/headers/RPCs), local-only `SharedPreferences` storage, Android `allowBackup="false"` and `data_extraction_rules.xml`, iOS `PrivacyInfo.xcprivacy`, revoked `send_quiet_nod`, and release fail-fast config.
- [ ] **Flutter 3.50, WCAG 2.2, and `3.1x` Dynamic Type (`AGENTS.md` Section 3):** Used `package:material_ui` and `package:cupertino_ui`, preserved Warm Dark and Warm Paper contrast floors (`>= 7.0:1` primary text, `>= 3.0:1` `controlBorder`), bundled offline fonts only, verified `>= 52dp`/`>= 56dp` targets, full `Semantics` flags, reduced-motion clamping, and `3.1x` reflow at `320x568`. Regenerated Retina goldens if UI changed.
- [ ] **Cloudflare Pages `dist_site/` and CSP (`site/_headers`):** Verified `bash tools/build_cloudflare_site.sh` succeeds, public pages contain zero JS/trackers, and strict CSP directives remain intact.
- [ ] **Prose style and domain hygiene:** Verified active voice, straight ASCII quotes, zero emoji, zero exclamation marks, zero em/en dashes, and canonical `readchairside.com` / `com.readchairside.app` identifiers only.

## Verification Output

```text
Paste outputs from:
  bash tools/build_cloudflare_site.sh
  deno test supabase/functions/
  cd app && flutter analyze && flutter test
```
