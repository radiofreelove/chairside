import 'dart:convert';

/// The example payload printed in the wire format specification.
///
/// Returned as fresh nested maps on every call, so a test can damage one copy
/// without touching another.
Map<String, Object?> specificationEdition() =>
    jsonDecode(_specificationEditionJson) as Map<String, Object?>;

/// The single story inside [specificationEdition].
Map<String, Object?> specificationStory() =>
    (specificationEdition()['stories']! as List<Object?>).single!
        as Map<String, Object?>;

/// Returns an edition whose stories are copies of the example with new ids.
Map<String, Object?> editionWithStories(int count) {
  final edition = specificationEdition();
  edition['stories'] = [
    for (var i = 0; i < count; i++) specificationStory()..['id'] = storyId(i),
  ];
  return edition;
}

/// A stable lowercase UUID for test story number [index].
String storyId(int index) =>
    '6f1c0a52-8e2b-4c47-9a53-0d6f3a1c${index.toRadixString(16).padLeft(4, '0')}';

const _specificationEditionJson = '''
{
  "format": "chairside.edition",
  "version": 1,
  "edition_date": "2027-01-15",
  "published_at": "2027-01-15T08:21:04Z",
  "stories": [
    {
      "id": "6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7e",
      "cancer_tag": "Supportive Care",
      "evidence_stage": "phase3_trial",
      "jurisdiction": "international",
      "approval_pathway": "none",
      "is_supportive_care": true,
      "badge": "Phase 3 trial · Nausea prevention",
      "headline": "Adding olanzapine lowered severe nausea after chemotherapy in a randomized trial.",
      "why_it_matters": "Preventing nausea helps people stay on schedule and feel steadier between infusions. In this trial, 74 percent of patients who received the added pill had no vomiting in the first five days, compared with 45 percent given standard care alone.",
      "key_takeaways": [
        {
          "label": "By the numbers",
          "text": "Complete nausea control reached 74 percent with the added medicine versus 45 percent with standard care."
        },
        {
          "label": "The catch",
          "text": "Daytime sleepiness was more common during the first two days after treatment."
        },
        {
          "label": "Who was studied",
          "text": "380 adults starting high-nausea chemotherapy across multiple cancer centers."
        }
      ],
      "how_it_works": "Olanzapine blocks chemical signals in the brain that trigger nausea after infusion. Adults receiving high-nausea chemotherapy took either low-dose olanzapine or a placebo alongside standard anti-nausea medicines.",
      "whats_missing": "This was a randomized, double-blind trial of 380 adults. More patients taking olanzapine felt sleepy on day two, and the pill is used off-label for nausea prevention in many clinics. Ask your care team whether it fits your other medicines.",
      "glossary": [
        {
          "term": "Phase 3 trial",
          "definition": "A large clinical study that compares a new approach directly against current standard care."
        }
      ],
      "primary_source": {
        "title": "Olanzapine for the Prevention of Chemotherapy-Induced Nausea and Vomiting",
        "publisher": "The New England Journal of Medicine",
        "url": "https://doi.org/10.1056/NEJMoa1515725",
        "published_on": "2027-01-10",
        "credit": "Trial details from ClinicalTrials.gov record NCT02116530, read on 2027-01-15, summarized by Chairside.",
        "identifiers": {
          "doi": "10.1056/NEJMoa1515725",
          "nct": "NCT02116530",
          "pmid": "27411234"
        }
      },
      "audit": {
        "rules_passed": 58,
        "composite_score": 89,
        "verified_claims": 11,
        "drafter_model": "gemini-helium",
        "auditor_models": [
          "@cf/meta/llama-4-scout-17b-16e-instruct",
          "@cf/mistralai/mistral-small-3.1-24b-instruct"
        ]
      },
      "correction_note": null,
      "updated_at": "2027-01-15T08:21:04Z"
    }
  ],
  "retracted_ids": []
}
''';
