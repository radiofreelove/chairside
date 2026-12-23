import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import '../json/json_at.dart';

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
        queryParameters: {'mailto': 'editorial@readchairside.com'},
      ),
    );
  } on PageFetchException {
    return const {IntegritySignal.unreachable};
  }
  final paper = page.isFine
      ? jsonAt<Map<String, Object?>>(page.json, 'message')
      : null;
  if (paper == null) return const {IntegritySignal.unreachable};
  return {
    for (final title in jsonTextsAt(paper, 'title')) ?_signalInTitle(title),
    for (final update in jsonListAt(paper, 'updated-by'))
      if (jsonAt<String>(update, 'type') case final type)
        if (!_harmless.contains(type))
          _signals[type] ?? IntegritySignal.correction,
  };
}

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
