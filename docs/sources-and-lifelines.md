# Sources and Lifelines

`config/sources.json` registers 20 audited primary sources: FDA oncology approvals, FDA press releases, FDA MedWatch, EMA news, MHRA GOV.UK search, PubMed major journals, supportive care, Cochrane, Europe PMC OA, ClinicalTrials.gov v2 Phase 3 results, NCI news releases, NCI Cancer Currents, Triage Cancer RSS, PubMed psycho-oncology, PubMed caregiver supportive, Europe PMC caregiver OA, NCI caregiver updates, PAN fund tracker, HealthWell fund tracker, and the polite 24-lifeline intake probe.

`config/lifelines_seed.json` stores 24 verified US programs across 7 categories. Every program defaults to `verify_on_site` until live watchdog sweeps run.
