-- Chairside verified sources and sample published stories.
-- Every endpoint below is an active public endpoint for the named source.
-- Gemini and the ingestion Edge Function own live updates to this data.
-- This seed file gives a fresh database the same verified source list and
-- the same six sample stories the app bundles for offline use.

insert into sources (name, feed_url, source_kind) values
  ('PubMed E-utilities search', 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi', 'api'),
  ('PubMed E-utilities fetch', 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi', 'api'),
  ('ClinicalTrials.gov API v2', 'https://clinicaltrials.gov/api/v2/studies', 'api'),
  ('FDA Drugs RSS', 'https://www.fda.gov/about-fda/contact-fda/stay-informed/rss-feeds/drugs/rss.xml', 'rss'),
  ('FDA Press Releases RSS', 'https://www.fda.gov/about-fda/contact-fda/stay-informed/rss-feeds/press-releases/rss.xml', 'rss'),
  ('FDA DISCO RSS', 'https://www.fda.gov/about-fda/contact-fda/stay-informed/rss-feeds/disco/rss.xml', 'rss'),
  ('openFDA drug approvals API', 'https://api.fda.gov/drug/drugsfda.json', 'api'),
  ('NPR Shots RSS', 'https://feeds.npr.org/103537970/rss.xml', 'rss'),
  ('NPR Health RSS', 'https://feeds.npr.org/1128/rss.xml', 'rss'),
  ('STAT News Biotech RSS', 'https://www.statnews.com/category/biotech/feed/', 'rss'),
  ('STAT News Pharma RSS', 'https://www.statnews.com/category/pharma/feed/', 'rss'),
  ('STAT News In the Lab RSS', 'https://www.statnews.com/category/in-the-lab/feed/', 'rss'),
  ('Nature Cancer RSS', 'https://www.nature.com/natcancer.rss', 'rss'),
  ('Nature Medicine RSS', 'https://www.nature.com/nm.rss', 'rss'),
  ('Nature Cancer Subjects RSS', 'https://www.nature.com/subjects/cancer.rss', 'rss'),
  ('NCI Syndication RSS reference', 'https://www.cancer.gov/syndication/rss', 'reference')
on conflict (feed_url) do nothing;

-- Source query notes.
-- PubMed search terms: MeSH neoplasms plus Phase II or Phase III or
-- randomized controlled trial, humans only, and NOT mice, rats, or tumor
-- cell lines.
-- ClinicalTrials.gov query: interventional Phase 2 and Phase 3 oncology
-- studies with aggFilters set to results:with.

insert into stories
  (badge, cancer_tag, headline, why_it_matters, layer_two_body,
   study_context, primary_source_label, primary_source_url,
   evidence_stage, status, nod_count, published_at)
values
  (
    'FDA Approval - Breast Cancer', 'Breast',
    'FDA approves a new targeted therapy for hormone receptor positive breast cancer',
    'Datopotamab deruxtecan gives people whose cancer grew after hormone therapy and chemotherapy a treatment aimed at a protein on the cancer cell surface. In the study, it held the cancer steady for a median of 6.9 months, compared with 4.9 months on standard chemotherapy.',
    'The drug pairs an antibody that finds the TROP2 protein with a chemotherapy payload it carries into the cell. The FDA based the approval on the TROPION-Breast01 study in people with hormone receptor positive, HER2 negative breast cancer that could not be removed by surgery or had spread. The most common side effects were mouth sores, nausea, and fatigue, and lung inflammation occurred in a small share of patients.',
    'Study context and limits: Phase III study, 732 patients, median progression-free survival 6.9 months compared with 4.9 months. Results measure time without the cancer growing, not overall survival, and follow-up continues.',
    'Read the FDA approval summary',
    'https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-datopotamab-deruxtecan-dlnk-unresectable-or-metastatic-hr-positive-her2-negative-breast',
    'fda_approval', 'published', 128, now()
  ),
  (
    'FDA Approval - Lung Cancer', 'Lung',
    'FDA approves a two-drug first treatment for a common form of lung cancer',
    'Amivantamab with lazertinib offers a chemotherapy-free first option for people with EGFR-mutated non-small cell lung cancer. In the study, the pair held the cancer steady for a median of 23.7 months, compared with 16.6 months on osimertinib alone.',
    'Amivantamab is an antibody that blocks two growth signals, EGFR and MET, and lazertinib is a daily tablet that blocks EGFR from inside the cell. Using both at the start aims to slow the ways the cancer usually learns to resist a single tablet. Blood clots were more common with the pair, so the first months include preventive blood-thinning medicine for many patients.',
    'Study context and limits: Phase III MARIPOSA study, 1074 patients, median progression-free survival 23.7 months compared with 16.6 months. The comparison drug is a strong standard option, and added benefit comes with added side effects that need monitoring.',
    'Read the FDA approval summary',
    'https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-amivantamab-vmjw-lazertinib-advanced-non-small-cell-lung-cancer',
    'fda_approval', 'published', 214, now()
  ),
  (
    'FDA Approval - GI Cancer', 'GI',
    'FDA approves immunotherapy with chemotherapy around surgery for stomach cancer',
    'Adding durvalumab to standard chemotherapy before and after surgery helped more people reach two years without the cancer returning. In the study, 67.2 percent of people were free of events at two years, compared with 58.5 percent on chemotherapy alone.',
    'Durvalumab helps the immune system notice cancer cells, and the FLOT chemotherapy combination is a standard treatment around surgery for stomach and gastroesophageal junction cancers. Treating before surgery can shrink the tumor, and continuing after surgery aims at cancer cells that scans cannot see. Side effect rates were similar in both groups, which matters for people recovering from a major operation.',
    'Study context and limits: Phase III MATTERHORN study, 948 patients, two-year event-free survival 67.2 percent compared with 58.5 percent. The study covers cancers that surgeons planned to remove, so results do not extend to cancer that has already spread widely.',
    'Read the FDA approval summary',
    'https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-durvalumab-resectable-gastric-and-gastroesophageal-junction-adenocarcinoma',
    'fda_approval', 'published', 96, now()
  ),
  (
    'FDA Approval - Blood Cancer Care', 'Blood',
    'FDA approves a new option for chronic graft-versus-host disease after transplant',
    'Axatilimab gives people a further option when chronic graft-versus-host disease has not settled after two earlier treatments. In the study, 75 percent of people on the lowest dose saw their symptoms improve.',
    'After a donor stem cell transplant, donor immune cells can inflame the skin, mouth, eyes, liver, and lungs. Axatilimab blocks a signal that drives that inflammation and the scarring that can follow. It is given as an infusion every two weeks, and the study tracked infections and infusion reactions alongside symptom response.',
    'Study context and limits: Phase II AGAVE-201 study, 241 patients, overall response 75 percent at the 0.15 mg per kg dose. The study had no comparison group, so it shows response rates rather than proof of advantage over another treatment.',
    'Read the FDA approval summary',
    'https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-axatilimab-csfr-chronic-graft-versus-host-disease',
    'fda_approval', 'published', 87, now()
  ),
  (
    'FDA Approval - Prostate Cancer', 'Prostate',
    'FDA approves darolutamide with hormone therapy for metastatic prostate cancer',
    'Darolutamide added to hormone therapy lowered the risk of the cancer growing or of death by 46 percent in the study. It gives people an option that does not require chemotherapy.',
    'Darolutamide blocks the androgen receptor, which prostate cancer uses to grow, and it is taken as tablets twice a day with hormone therapy. In the ARANOTE study, the median time without the cancer growing had not been reached on darolutamide, compared with 25.0 months on hormone therapy alone. Fatigue and other side effects occurred at rates close to the comparison group.',
    'Study context and limits: Phase III ARANOTE study, 669 patients, 46 percent lower risk of progression or death, median progression-free survival not reached compared with 25.0 months. Longer follow-up will show whether the early advantage becomes longer overall survival.',
    'Read the FDA approval summary',
    'https://www.fda.gov/drugs/resources-information-approved-drugs/fda-approves-darolutamide-metastatic-castration-sensitive-prostate-cancer',
    'fda_approval', 'published', 143, now()
  ),
  (
    'Phase III Trial - Supportive Care', 'Supportive Care',
    'A low dose of olanzapine added to standard medicine reduced chemotherapy nausea',
    'In a large study, adding a low 5 mg dose of olanzapine to standard anti-nausea medicine helped more people get through the days after chemotherapy without vomiting. Complete response in the delayed phase was 79 percent, compared with 66 percent without it.',
    'Nausea often peaks two to five days after treatment, after people have gone home. Olanzapine blocks several of the signals involved, and the J-FORCE study used a 5 mg dose rather than 10 mg to limit sleepiness. Drowsiness still occurred, so timing the dose in the evening and checking other sedating medicines matters.',
    'Study context and limits: Phase III J-FORCE study, 705 patients receiving cisplatin-based chemotherapy, complete response 79 percent compared with 66 percent in the delayed phase. Results cover cisplatin regimens, and people on other regimens may see smaller gains.',
    'Read the study record summary',
    'https://pubmed.ncbi.nlm.nih.gov/31873990/',
    'phase_3_trial', 'published', 231, now()
  );
