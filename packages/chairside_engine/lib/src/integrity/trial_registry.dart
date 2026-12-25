import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import '../json/json_at.dart';
import '../pipeline/worker_queue.dart';
import '../sources/clinical_trials.dart';

/// Maximum number of NCT identifiers requested in one ClinicalTrials.gov batch.
const trialMaxBatchSize = 100;

/// Maximum URL length allowed for a batched ClinicalTrials.gov request.
const trialMaxUrlLength = 2000;

const _trialFields =
    'NCTId,BriefTitle,OfficialTitle,OverallStatus,Phase,'
    'DesignAllocation,DesignMasking,EnrollmentCount';

/// Normalizes a ClinicalTrials.gov identifier for deduplication and matching.
String normalizeNct(String nct) => nct.trim().toUpperCase();

/// What the registry said about one trial.
typedef TrialAnswer = ({
  TrialRegistryRecord? record,
  Set<IntegritySignal> signals,
});

/// Reads the entry [nct] at ClinicalTrials.gov.
Future<TrialAnswer> readTrial(PageFetcher pages, String nct) async {
  final normalized = normalizeNct(nct);
  final FetchedPage page;
  try {
    page = await pages.fetch(
      Uri.https('clinicaltrials.gov', '/api/v2/studies/$normalized', {
        'format': 'json',
        'fields': _trialFields,
      }),
    );
  } on PageFetchException {
    return _unreachable;
  }
  if (page.statusCode == 404) {
    return _notFound;
  }
  final record = page.isFine ? trialRecordFrom(page.json) : null;
  if (record == null) return _unreachable;
  return (record: record, signals: trialSignals(record));
}

/// Reads entries for [ncts] at ClinicalTrials.gov in bounded, deduplicated
/// batch queries.
///
/// Returns a map keyed by normalized NCT (`normalizeNct`). Any requested NCT
/// missing from a successful batch response maps to
/// `{IntegritySignal.trialNotFound}`. Any batch request failure maps every NCT
/// in that chunk to `{IntegritySignal.unreachable}`.
Future<Map<String, TrialAnswer>> readTrialsBatch(
  PageFetcher pages,
  Iterable<String> ncts, {
  int maxBatchSize = trialMaxBatchSize,
  int maxUrlLength = trialMaxUrlLength,
}) async {
  final unique = <String>{
    for (final raw in ncts)
      if (normalizeNct(raw) case final normalized when normalized.isNotEmpty)
        normalized,
  };
  if (unique.isEmpty) return const {};

  final chunks = _chunkNcts(
    unique.toList(),
    maxBatchSize: maxBatchSize,
    maxUrlLength: maxUrlLength,
  );
  final batchMaps = await runBounded(
    chunks,
    (chunk) => _fetchTrialsBatch(pages, chunk),
    limit: studiesAtOnce,
  );
  return {for (final map in batchMaps) ...map};
}

Uri _trialsBatchUri(List<String> chunk) =>
    Uri.https('clinicaltrials.gov', '/api/v2/studies', {
      'filter.ids': chunk.join(','),
      'pageSize': '${chunk.length}',
      'format': 'json',
      'fields': _trialFields,
    });

List<List<String>> _chunkNcts(
  List<String> ncts, {
  required int maxBatchSize,
  required int maxUrlLength,
}) {
  final chunks = <List<String>>[];
  var current = <String>[];
  for (final nct in ncts) {
    if (current.isEmpty) {
      current.add(nct);
      continue;
    }
    final candidate = [...current, nct];
    if (candidate.length <= maxBatchSize &&
        _trialsBatchUri(candidate).toString().length <= maxUrlLength) {
      current = candidate;
    } else {
      chunks.add(current);
      current = [nct];
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

Future<Map<String, TrialAnswer>> _fetchTrialsBatch(
  PageFetcher pages,
  List<String> chunk,
) async {
  Map<String, TrialAnswer> allUnreachable() => {
    for (final nct in chunk) nct: _unreachable,
  };
  final FetchedPage page;
  try {
    page = await pages.fetch(_trialsBatchUri(chunk));
  } on PageFetchException {
    return allUnreachable();
  }
  final studies = page.isFine
      ? jsonAt<List<Object?>>(page.json, 'studies')
      : null;
  if (studies == null) return allUnreachable();
  final requested = chunk.toSet();
  final found = <String, TrialAnswer>{};
  for (final study in studies) {
    final rawNct = jsonAt<String>(
      study,
      'protocolSection.identificationModule.nctId',
    );
    if (rawNct == null) continue;
    final normalized = normalizeNct(rawNct);
    if (!requested.contains(normalized)) continue;
    final record = trialRecordFrom(study);
    found[normalized] = record == null
        ? _unreachable
        : (record: record, signals: trialSignals(record));
  }
  return {for (final nct in chunk) nct: found[nct] ?? _notFound};
}

const TrialAnswer _notFound = (
  record: null,
  signals: {IntegritySignal.trialNotFound},
);

const TrialAnswer _unreachable = (
  record: null,
  signals: {IntegritySignal.unreachable},
);

/// What the status of a trial says against it.
Set<IntegritySignal> trialSignals(TrialRegistryRecord record) => {
  ?switch (record.status) {
    'TERMINATED' => IntegritySignal.trialTerminated,
    'WITHDRAWN' => IntegritySignal.trialWithdrawn,
    'SUSPENDED' => IntegritySignal.trialSuspended,
    _ => null,
  },
};

/// Finds the trial behind the PubMed record [pmid] in Europe PMC's data links.
///
/// Gives null when there is no trial, more than one, or no answer. The links
/// come from text mining, so the caller still has to compare the subjects.
Future<String?> linkedTrial(PageFetcher pages, String pmid) async {
  final FetchedPage page;
  try {
    page = await pages.fetch(
      Uri.https(
        'www.ebi.ac.uk',
        '/europepmc/webservices/rest/MED/$pmid/datalinks',
        {'format': 'json'},
      ),
    );
  } on PageFetchException {
    return null;
  }
  if (!page.isFine) return null;
  final trials = {
    for (final category in jsonListAt(page.json, 'dataLinkList.Category'))
      if (jsonAt<String>(category, 'Name') == 'Clinical Trials')
        for (final section in jsonListAt(category, 'Section'))
          for (final link in jsonListAt(section, 'Linklist.Link'))
            if (jsonAt<String>(link, 'Target.Identifier.ID') case final id?)
              if (_trialNumber.hasMatch(id)) id,
  };
  return trials.length == 1 ? trials.single : null;
}

final _trialNumber = RegExp(r'^NCT\d{8}$');

/// Whether [trial] and [paper] seem to be about the same study.
///
/// Two fifths of the telling words in the registry's title must be in the
/// paper. On 116 cancer trial papers from 2026 that name their own trial, this
/// kept 93 percent of the true pairs and 2 percent of the false ones.
bool isSameSubject(TrialRegistryRecord trial, SourceRecord paper) {
  final telling = {
    for (final match in _word.allMatches((trial.title ?? '').toLowerCase()))
      if (!_commonTrialWords.contains(match[0])) match[0]!,
  };
  if (telling.isEmpty) return false;
  final text = '${paper.title} ${paper.text}'.toLowerCase();
  return telling.where(text.contains).length * 5 >= telling.length * 2;
}

final _word = RegExp('[a-z][a-z0-9-]{3,}');

const _commonTrialWords = {
  'adults',
  'advanced',
  'after',
  'among',
  'blind',
  'blinded',
  'cancer',
  'cancers',
  'center',
  'clinical',
  'combination',
  'compare',
  'comparing',
  'comparison',
  'controlled',
  'double',
  'effect',
  'effectiveness',
  'effects',
  'efficacy',
  'either',
  'evaluate',
  'evaluating',
  'following',
  'group',
  'international',
  'investigate',
  'label',
  'multicenter',
  'multicentre',
  'open',
  'parallel',
  'participants',
  'patient',
  'patients',
  'people',
  'phase',
  'placebo',
  'plus',
  'prospective',
  'randomised',
  'randomized',
  'receiving',
  'safety',
  'study',
  'subjects',
  'therapy',
  'treatment',
  'trial',
  'trials',
  'undergoing',
  'versus',
  'with',
  'without',
  'women',
};
