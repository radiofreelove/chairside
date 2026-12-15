/// Candidates, model answers and a fake intake shared by the nightly and
/// desk tests.
library;

import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';

/// The real, reviewed source list.
SourceList realSources() =>
    SourceList.parse(File('../../config/sources.json').readAsStringSync());

/// Abstract text with every number the good draft uses.
const nauseaAbstract =
    'In this randomized phase 3 trial, 640 adult patients receiving '
    'chemotherapy were assigned to the added medicine or placebo. The '
    'primary end point was complete response, defined as no vomiting and no '
    'rescue medication during the five days after chemotherapy. Complete '
    'response occurred in 68 percent of patients in the added-medicine group '
    'and 52 percent in the placebo group. Side effects were mild; the most '
    'common was constipation.';

/// A screened item from [sourceId], as intake would hand it over.
ScreenedCandidate screened(
  SourceList sources, {
  required String sourceId,
  required int n,
  String title =
      'Added medicine for chemotherapy nausea: a randomized phase 3 trial',
  String text = nauseaAbstract,
  CandidateStatus status = CandidateStatus.awaitingTriage,
  String? reason,
  String? clusterKey,
  String? nct,
  String? publishedOn = '2026-12-10',
}) {
  final source = sources.byId(sourceId)!;
  final candidate = ScreenedCandidate(
    FetchedItem(
      source: source,
      url: 'https://pubmed.ncbi.nlm.nih.gov/${43000000 + n}/',
      title: title,
      publicText: text,
      publisher: 'Example J Oncol',
      publishedOn: publishedOn == null
          ? null
          : CalendarDate.tryParse(publishedOn),
      pmid: '${43000000 + n}',
      nct: nct,
      publicationTypes: const ['Randomized Controlled Trial'],
    ),
    'url:${n.toRadixString(16).padLeft(64, '0')}',
  )..clusterKey = clusterKey ?? 'pmid:${43000000 + n}';
  switch (status) {
    case CandidateStatus.filteredOut:
      candidate.drop(reason ?? 'stale');
    case CandidateStatus.quarantined:
      candidate.quarantine(reason ?? 'trial_terminated');
    default:
      break;
  }
  return candidate;
}

/// An intake that returns [items] once and nothing after.
RunIntake fakeIntake(List<ScreenedCandidate> items, {List<String>? failing}) {
  var calls = 0;
  return ({
    required Set<String> knownUrlKeys,
    required Set<String> knownClusterKeys,
  }) async {
    calls++;
    final fresh = calls == 1
        ? items.where((c) => !knownUrlKeys.contains(c.urlKey)).toList()
        : <ScreenedCandidate>[];
    final health = <SourceHealth>[
      for (final id in {for (final c in items) c.item.source.id})
        SourceHealth(id)..itemCount = calls == 1 ? items.length : 0,
      for (final id in failing ?? const <String>[])
        SourceHealth(id)..error = 'HTTP 503 from the source',
    ];
    return IntakeResult(health: health, report: ScreenReport(fresh));
  };
}

Map<String, Object?> triageAnswer({
  bool news = true,
  String stage = 'phase3_trial',
}) => {
  'is_patient_news': news,
  'reason': 'A phase 3 result on preventing vomiting.',
  'evidence_stage': stage,
  'approval_pathway': 'none',
  'jurisdiction': 'international',
  'cancer_tag': 'Supportive Care',
  'is_supportive_care': true,
};

/// A draft that passes every rule and the gate against [nauseaAbstract].
Map<String, Object?> draftAnswer() => {
  'badge': 'Phase 3 trial, nausea prevention',
  'headline':
      'An added medicine helped prevent vomiting after chemotherapy in a '
      'large trial.',
  'why_it_matters':
      'Vomiting can make chemotherapy harder to get through. In this trial, '
      '68 percent of people who took the added medicine had no vomiting '
      'and needed no rescue medicine, against 52 percent with placebo. You '
      'can ask your care team whether it could fit your treatment.',
  'layer_two_body':
      'The trial included 640 adults having chemotherapy. They were randomly '
      'assigned to the added medicine or a placebo. The main measure was '
      'complete response, meaning no vomiting and no rescue medicine in the '
      'five days after chemotherapy. Complete response occurred in 68 '
      'percent of people in the added-medicine group and 52 percent in the '
      'placebo group.',
  'study_context':
      'This was a randomized phase 3 trial. Side effects were mild, and the '
      'most common was constipation. The source does not say whether the '
      'benefit lasts over later rounds of treatment.',
  'glossary': [
    {
      'term': 'Placebo',
      'definition': 'A dummy treatment with no active medicine in it.',
    },
  ],
  'self_scores': {
    'evidence_stage': 22,
    'patient_relevance': 20,
    'clarity': 24,
    'constructive_hope': 19,
  },
};

Map<String, Object?> factCheckAnswer() => {
  'claims': [
    {
      'field': 'layer_two_body',
      'claim': '640 adults',
      'source_quote': '640 adult patients receiving chemotherapy',
      'supported': true,
    },
    {
      'field': 'why_it_matters',
      'claim': 'It works for everyone',
      'source_quote': 'works for every patient',
      'supported': false,
    },
  ],
};

/// Answers each job with the good answer, or [triageFor] for triage.
String? goodAnswers(
  String display,
  String key,
  Object? request, {
  Map<String, Object?> Function(String key)? triageFor,
}) {
  if (display.endsWith('-triage')) {
    return jsonEncode(triageFor?.call(key) ?? triageAnswer());
  }
  if (display.endsWith('-draft')) return jsonEncode(draftAnswer());
  return jsonEncode(factCheckAnswer());
}
