import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import '../json/json_at.dart';
import '../pipeline/worker_queue.dart';

/// Maximum number of DOIs requested in a single Crossref `/works` batch call.
const crossrefMaxBatchSize = 50;

/// Maximum URL length allowed for a batched Crossref `/works` request.
const crossrefMaxUrlLength = 2000;

const _crossrefMailto = 'editorial@readchairside.com';
const _singleSelect = 'title,updated-by';
const _batchSelect = 'DOI,title,updated-by';

/// Asks Crossref whether anything was published against the paper [doi].
///
/// Crossref also carries the Retraction Watch notices. A paper that Crossref
/// does not know cannot be checked, so it counts as unreachable.
Future<Set<IntegritySignal>> crossrefSignals(
  PageFetcher pages,
  String doi,
) async {
  final FetchedPage page;
  try {
    page = await pages.fetch(
      Uri(
        scheme: 'https',
        host: 'api.crossref.org',
        pathSegments: ['works', normalizeDoi(doi)],
        queryParameters: const {
          'select': _singleSelect,
          'mailto': _crossrefMailto,
        },
      ),
    );
  } on PageFetchException {
    return const {IntegritySignal.unreachable};
  }
  final paper = page.isFine
      ? jsonAt<Map<String, Object?>>(page.json, 'message')
      : null;
  if (paper == null) return const {IntegritySignal.unreachable};
  return _signalsFromWork(paper);
}

/// Asks Crossref about [dois] in bounded, deduplicated `/works` batch queries.
///
/// Returns a map keyed by normalized DOI (`normalizeDoi`). Every requested DOI
/// missing from a batch response, or belonging to a failed batch, maps to
/// `{IntegritySignal.unreachable}`.
Future<Map<String, Set<IntegritySignal>>> crossrefSignalsBatch(
  PageFetcher pages,
  Iterable<String> dois, {
  int maxBatchSize = crossrefMaxBatchSize,
  int maxUrlLength = crossrefMaxUrlLength,
}) async {
  final unique = <String>{};
  final withCommas = <String>{};
  for (final raw in dois) {
    final normalized = normalizeDoi(raw);
    if (normalized.isEmpty) continue;
    if (normalized.contains(',')) {
      withCommas.add(normalized);
    } else {
      unique.add(normalized);
    }
  }
  if (unique.isEmpty && withCommas.isEmpty) return const {};

  final results = <String, Set<IntegritySignal>>{};
  if (unique.isNotEmpty) {
    final chunks = _chunkDois(
      unique.toList(),
      maxBatchSize: maxBatchSize,
      maxUrlLength: maxUrlLength,
    );
    final batchMaps = await runBounded(
      chunks,
      (chunk) => _fetchBatch(pages, chunk),
      limit: studiesAtOnce,
    );
    for (final map in batchMaps) {
      results.addAll(map);
    }
  }
  if (withCommas.isNotEmpty) {
    final commaList = withCommas.toList();
    final answers = await runBounded(
      commaList,
      (doi) => crossrefSignals(pages, doi),
      limit: studiesAtOnce,
    );
    for (final (index, doi) in commaList.indexed) {
      results[doi] = answers[index];
    }
  }
  return results;
}

Uri _batchUri(List<String> chunk) => Uri(
  scheme: 'https',
  host: 'api.crossref.org',
  pathSegments: const ['works'],
  queryParameters: {
    'filter': [for (final doi in chunk) 'doi:$doi'].join(','),
    'select': _batchSelect,
    'rows': '${chunk.length}',
    'mailto': _crossrefMailto,
  },
);

List<List<String>> _chunkDois(
  List<String> dois, {
  required int maxBatchSize,
  required int maxUrlLength,
}) {
  final chunks = <List<String>>[];
  var current = <String>[];
  for (final doi in dois) {
    if (current.isEmpty) {
      current.add(doi);
      continue;
    }
    final candidate = [...current, doi];
    if (candidate.length <= maxBatchSize &&
        _batchUri(candidate).toString().length <= maxUrlLength) {
      current = candidate;
    } else {
      chunks.add(current);
      current = [doi];
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

Future<Map<String, Set<IntegritySignal>>> _fetchBatch(
  PageFetcher pages,
  List<String> chunk,
) async {
  Map<String, Set<IntegritySignal>> allUnreachable() => {
    for (final doi in chunk) doi: const {IntegritySignal.unreachable},
  };
  final FetchedPage page;
  try {
    page = await pages.fetch(_batchUri(chunk));
  } on PageFetchException {
    return allUnreachable();
  }
  final items = page.isFine
      ? jsonAt<List<Object?>>(page.json, 'message.items')
      : null;
  if (items == null) return allUnreachable();
  final requested = chunk.toSet();
  final found = <String, Set<IntegritySignal>>{};
  for (final item in items) {
    final rawDoi = jsonAt<String>(item, 'DOI');
    if (rawDoi == null) continue;
    final normalized = normalizeDoi(rawDoi);
    if (!requested.contains(normalized)) continue;
    found[normalized] = _signalsFromWork(item);
  }
  return {
    for (final doi in chunk)
      doi: found[doi] ?? const {IntegritySignal.unreachable},
  };
}

Set<IntegritySignal> _signalsFromWork(Object? paper) => {
  for (final title in jsonTextsAt(paper, 'title')) ?_signalInTitle(title),
  for (final update in jsonListAt(paper, 'updated-by'))
    if (jsonAt<String>(update, 'type') case final type)
      if (!_harmless.contains(type))
        _signals[type] ?? IntegritySignal.correction,
};

/// Kinds of update that do not change what a paper found.
const _harmless = {'addendum', 'clarification', 'new_edition', 'new_version'};

/// Every other kind that is not in this list is treated as a correction, so a
/// notice of an unknown kind still stops a story.
const _signals = {
  'retraction': IntegritySignal.retraction,
  'withdrawal': IntegritySignal.withdrawal,
  'removal': IntegritySignal.withdrawal,
  'expression_of_concern': IntegritySignal.expressionOfConcern,
  'partial_retraction': IntegritySignal.partialRetraction,
};

final _retracted = RegExp(r'^\W*retracted\b', caseSensitive: false);
final _withdrawn = RegExp(r'^\W*(?:withdrawn|removed)\b', caseSensitive: false);

IntegritySignal? _signalInTitle(String title) => _retracted.hasMatch(title)
    ? IntegritySignal.retraction
    : _withdrawn.hasMatch(title)
    ? IntegritySignal.withdrawal
    : null;
