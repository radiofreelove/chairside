# Sources and Lifelines

`config/sources.json` registers 17 audited primary discovery sources: FDA oncology approvals, FDA press releases, FDA MedWatch, EMA news, MHRA GOV.UK search, PubMed major journals, supportive care, Cochrane, Europe PMC OA, ClinicalTrials.gov v2 Phase 3 results, NCI news releases, NCI Cancer Currents, Triage Cancer RSS, PubMed psycho-oncology, PubMed caregiver supportive, Europe PMC caregiver OA, and PubMed financial toxicity.

`config/lifelines_seed.json` stores 24 verified US programs across 7 categories (including Mercy Medical Angels for travel and TotalAssist for PAF and PAN copay grants, with closed Lazarex and legacy PAN entries removed). Umbrella multi-fund portals default to `verify_on_site`, and weekly watchdog sweeps probe active non-retired programs politely, classifying cross-domain redirects and multi-fund hubs as `verify_on_site`.
