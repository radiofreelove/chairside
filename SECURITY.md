# Security, Privacy, and Urgent Clinical-Retraction Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| `1.0.x` (`main`) | Yes |

---

## Reporting Vulnerabilities, Privacy Leaks, or Urgent Retractions

Chairside does not operate a public bug-bounty program, but `the Editor` reviews every security, privacy, and clinical-integrity report promptly.

Email `editorial@readchairside.com` directly for:

- **Privacy or data-leak concerns:** Any regression that leaks `cancer_tag`, saved IDs, nod state, or user identifiers into network URLs, headers, backups, or server logs.
- **Backend, auth, or CSP vulnerabilities:** RLS bypasses, `X-Chairside-Cron-Secret` issues, `public.editor_allowlist` bypasses, prompt-injection escapes in `vet-candidates`, or `site/_headers` Content Security Policy weaknesses.
- **Urgent clinical retractions or safety defects:** Retracted studies, withdrawn approvals, broken `primary_source_url` destinations, or material figure errors requiring immediate flagging (`retraction_status = 'flagged'`).

> **Privacy Warning:** Never include your name, diagnosis, patient identifiers, lab values, treatment clinic, or any personal health information (PHI) when reporting a security issue or clinical error. Public GitHub Issues must remain strictly free of personal and medical data.

---

## Disclosure Expectations

- Do not open public GitHub Issues for exploitable security, authentication, or privacy defects before contacting `editorial@readchairside.com`.
- Include clear reproduction steps, affected file paths or URLs, and observed versus expected behavior.
- Avoid automated scanning against production Supabase or Cloudflare endpoints that disrupts service availability.
- Non-sensitive clinical summary corrections on published stories (figure, endpoint, or broken link mismatches without security impact) may be filed publicly using the [Clinical Summary Mismatch issue form](.github/ISSUE_TEMPLATE/clinical-summary-mismatch.yml).
