// Invented sources and drafts for the Editor's tests. No real study is
// described. The lung text matches the rules package's own fixture, which
// passes every rule with a composite of 84.

import 'dart:convert';

import 'package:chairside_editor/src/desk/models.dart';

const lungUrl = 'https://example.org/journals/clinical/2026/limited-spread';

const lungTitle = 'Radiation added to drug treatment for lung cancer';

const lungSource =
    'Radiation added to drug treatment for lung cancer with limited spread. '
    'Methods: In this randomized phase 3 trial at 60 hospitals in 9 '
    'countries, we assigned 420 adults with non-small cell lung cancer that '
    'had spread to no more than five sites, half to standard systemic '
    'therapy plus stereotactic radiation to each site and half to systemic '
    'therapy alone. The primary end point was progression-free survival. '
    'Results: Median progression-free survival was 14.2 months with '
    'radiation versus 9.8 months with systemic therapy alone (hazard ratio '
    'for progression or death, 0.62; 95% CI, 0.48 to 0.80; P<0.001). '
    'Radiation plus systemic therapy was superior to systemic therapy alone '
    'for progression-free survival. Overall survival data are immature; '
    'final results are expected in 2028. Grade 3 or higher adverse events '
    'were similar in the two groups (21% and 19%).';

const lungHeadline =
    'Adding radiation to drug treatment slowed lung cancer growth in a '
    'phase 3 trial.';

const lungWhy =
    'People with lung cancer that had spread to a few places lived a median '
    'of 14.2 months without their cancer growing when radiation was added, '
    'compared with 9.8 months with drug treatment alone. The trial has not '
    'yet shown whether people live longer.';

const lungLayerTwo =
    'The trial enrolled 420 adults with non-small cell lung cancer that had '
    'spread to no more than five places. All received standard drug '
    'treatment. Half also received focused radiation to each site. Serious '
    'side effects were similar in the two groups.';

const lungContext =
    'This was a randomized phase 3 trial at 60 hospitals in 9 countries. '
    'Overall survival results are expected in 2028.';

/// An `updated_at` with microseconds, as the desk sends it.
const lungUpdatedAt = '2026-12-15T09:30:12.345678+00:00';

String uuid(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, Object?> scores(int e, int p, int c, int h) => {
  'evidence_stage_score': e,
  'patient_relevance_score': p,
  'clarity_score': c,
  'constructive_hope_score': h,
};

/// A draft row as the desk's REST interface returns it for the review
/// screen.
Map<String, Object?> draftRow({
  int n = 1,
  int? candidateN,
  String status = 'needs_review',
  String retraction = 'clear',
  String headline = lungHeadline,
  bool supportive = false,
  bool gatePasses = true,
  String? publicText = lungSource,
  String updatedAt = lungUpdatedAt,
  String? approvedAt,
  String? publishedAt,
  String? editionDate,
  String? correctionNote,
  String? retractionNote,
  int version = 1,
  List<Object?> findings = const <Object?>[],
  List<Object?>? factCheck,
  int composite = 84,
}) {
  final candidateId = uuid(candidateN ?? (100 + n));
  return {
    'id': uuid(n),
    'candidate_id': candidateId,
    'version': version,
    'status': status,
    'retraction_status': retraction,
    'cancer_tag': supportive ? 'Supportive Care' : 'Lung',
    'evidence_stage': 'phase3_trial',
    'jurisdiction': 'international',
    'approval_pathway': 'none',
    'is_supportive_care': supportive,
    'badge': 'Phase 3 trial, lung cancer',
    'headline': headline,
    'why_it_matters': lungWhy,
    'layer_two_body': lungLayerTwo,
    'study_context': lungContext,
    'glossary': [
      {
        'term': 'Median',
        'definition': 'The middle value: half of people had a result above it.',
      },
    ],
    'primary_source': {
      'title': lungTitle,
      'publisher': 'Example Journal',
      'url': lungUrl,
      'published_on': '2026-12-01',
    },
    'correction_note': correctionNote,
    'findings': findings,
    'code_scores': scores(22, 19, 25, 18),
    'model_scores': scores(25, 25, 25, 25),
    'final_scores': scores(22, 19, 25, 18),
    'composite': composite,
    'gate_passes': gatePasses,
    'gate_reasons': gatePasses ? <Object?>[] : ['composite 70 is below 76'],
    'fact_check': factCheck,
    'fact_check_flags': factCheck
        ?.where(
          (c) =>
              c is Map &&
              (c['model_supported'] == false || c['quote_found'] == false),
        )
        .length,
    'prompt_version': '2026-12-15',
    'model': 'gemini-test-model',
    'approved_at': approvedAt,
    'published_at': publishedAt,
    'edition_date': editionDate,
    'flagged_at': null,
    'retraction_note': retractionNote,
    'created_at': '2026-12-15T06:00:00+00:00',
    'updated_at': updatedAt,
    'candidate': {
      'id': candidateId,
      'source_id': 'example_journal',
      'url': lungUrl,
      'title': lungTitle,
      'publisher': 'Example Journal',
      'published_on': '2026-12-01',
      'doi': '10.5555/example.1',
      'nct': null,
      'pmid': null,
      'license_tier': 'open_access',
      'public_text': publicText,
      'registry_metadata': null,
      'integrity': {'crossref': 'clear'},
      'editor_note': null,
      'text_purge_after': null,
      'source': {
        'name': 'Example Journal',
        'lane': 'journal',
        'authority': 'peer_reviewed_journal',
      },
    },
  };
}

DraftDetail draftDetail({
  int n = 1,
  int? candidateN,
  String status = 'needs_review',
  String retraction = 'clear',
  String headline = lungHeadline,
  bool supportive = false,
  bool gatePasses = true,
  String? publicText = lungSource,
  String? approvedAt,
  String? publishedAt,
  String? editionDate,
  String? correctionNote,
  int version = 1,
  List<Object?> findings = const <Object?>[],
  List<Object?>? factCheck,
}) => DraftDetail.fromJson(
  draftRow(
    n: n,
    candidateN: candidateN,
    status: status,
    retraction: retraction,
    headline: headline,
    supportive: supportive,
    gatePasses: gatePasses,
    publicText: publicText,
    approvedAt: approvedAt,
    publishedAt: publishedAt,
    editionDate: editionDate,
    correctionNote: correctionNote,
    version: version,
    findings: findings,
    factCheck: factCheck,
  ),
);

/// An unsigned token shaped like a session's access token, which the client
/// reads but never checks.
String fakeAccessToken() {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': uuid(9), 'role': 'authenticated', 'aal': 'aal2', 'exp': exp})}.'
      'signature';
}
