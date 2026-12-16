/// Step 3: integrity checks on candidates that survived screening.
library;

import 'dart:convert';

import '../net/safe_fetch.dart';
import '../registry/ct_study.dart';
import '../screen/screener.dart';
import '../sources/source_config.dart';

/// Crossref update types that remove a paper.
const _removingUpdates = {
  'retraction',
  'partial_retraction',
  'withdrawal',
  'removal',
};

/// Crossref update types that hold a paper back for the editor.
const _concernUpdates = {'expression_of_concern'};

/// Update types that make a work a notice about another work. A
/// `new_version` link, as on an updated Cochrane review, is not a notice.
const _noticeTypes = {
  'correction',
  'erratum',
  'corrigendum',
  'retraction',
  'partial_retraction',
  'withdrawal',
  'removal',
  'expression_of_concern',
  'addendum',
  'clarification',
};

/// What Crossref says about a DOI.
final class CrossrefStatus {
  const CrossrefStatus({
    required this.found,
    this.updatedBy = const [],
    this.updatesOthers = const [],
  });

  /// False when Crossref has no record (the DOI may be registered
  /// elsewhere).
  final bool found;

  /// Update types other works apply to this one, such as `retraction`.
  final List<String> updatedBy;

  /// Update types this work applies to others, such as `retraction` on a
  /// retraction notice or `new_version` on an updated review.
  final List<String> updatesOthers;

  bool get removed => updatedBy.any(_removingUpdates.contains);
  bool get concern => updatedBy.any(_concernUpdates.contains);

  /// Whether this work is itself a correction, retraction or similar notice.
  bool get isNotice => updatesOthers.any(_noticeTypes.contains);
}

/// Looks DOIs up in Crossref, which carries publisher notices and the
/// Retraction Watch database.
final class CrossrefClient {
  CrossrefClient(this._fetcher, {required this.mailto, Uri? baseUri})
    : baseUri = baseUri ?? Uri.parse('https://api.crossref.org/v1/works/');

  final SafeFetcher _fetcher;
  final String mailto;
  final Uri baseUri;

  Future<CrossrefStatus> lookup(String doi) async {
    final uri = baseUri.replace(
      pathSegments: [...baseUri.pathSegments.where((s) => s.isNotEmpty), doi],
      queryParameters: {'mailto': mailto},
    );
    try {
      final message = (await _fetcher.get(
        uri,
        accept: 'application/json',
      )).jsonObject['message'];
      if (message is! Map<String, Object?>) {
        throw FetchException(uri, 'Crossref response has no message');
      }
      return CrossrefStatus(
        found: true,
        updatedBy: _types(message['updated-by']),
        updatesOthers: _types(message['update-to']),
      );
    } on FetchException catch (error) {
      if (error.statusCode == 404) return const CrossrefStatus(found: false);
      rethrow;
    }
  }

  static List<String> _types(Object? list) => [
    if (list is List<Object?>)
      for (final entry in list.whereType<Map<String, Object?>>())
        if (entry['type'] case final String type) type.toLowerCase(),
  ];
}

/// Finds trial registrations that Europe PMC has linked to a PubMed record.
final class EuropePmcLinks {
  EuropePmcLinks(this._fetcher, {Uri? baseUri})
    : baseUri =
          baseUri ??
          Uri.parse(
            'https://www.ebi.ac.uk/europepmc/annotations_api/'
            'annotationsByArticleIds',
          );

  final SafeFetcher _fetcher;
  final Uri baseUri;

  Future<List<String>> trialNumbers(String pmid) async {
    final result = await _fetcher.get(
      baseUri.replace(
        queryParameters: {
          'articleIds': 'MED:$pmid',
          'type': 'Accession Numbers',
          'format': 'JSON',
        },
      ),
      accept: 'application/json',
    );
    final List<Object?> decoded;
    try {
      decoded = _decodeList(result.text);
    } on FormatException {
      throw FetchException(result.finalUri, 'Annotations were not JSON');
    }
    final found = <String>{};
    for (final article in decoded.whereType<Map<String, Object?>>()) {
      final annotations = article['annotations'];
      if (annotations is! List<Object?>) continue;
      for (final annotation in annotations.whereType<Map<String, Object?>>()) {
        final exact = annotation['exact'];
        if (exact is String) {
          final value = exact.trim().toUpperCase();
          if (RegExp(r'^NCT\d{8}$').hasMatch(value)) found.add(value);
        }
      }
    }
    return found.toList()..sort();
  }

  static List<Object?> _decodeList(String text) {
    final value = json.decode(text);
    if (value is List<Object?>) return value;
    throw const FormatException('Expected a list');
  }
}

/// Reads one study from ClinicalTrials.gov.
final class ClinicalTrialsLookup {
  ClinicalTrialsLookup(this._fetcher, {Uri? baseUri})
    : baseUri =
          baseUri ?? Uri.parse('https://clinicaltrials.gov/api/v2/studies/');

  final SafeFetcher _fetcher;
  final Uri baseUri;

  /// The study, or null when the registry has no such record.
  Future<CtStudy?> study(String nct) async {
    try {
      final result = await _fetcher.get(
        baseUri
            .resolve(nct)
            .replace(
              queryParameters: {
                'fields': ctStudyFields.join(','),
                'format': 'json',
              },
            ),
        accept: 'application/json',
      );
      return CtStudy.fromJson(result.jsonObject);
    } on FetchException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }
}

/// Runs the integrity checks on every active candidate.
///
/// A check that cannot reach its service records `unavailable` and leaves
/// the candidate active: the publish step and the weekly sweep check again
/// before anything reaches readers.
final class IntegrityChecker {
  IntegrityChecker({
    required this.crossref,
    required this.links,
    required this.trials,
  });

  final CrossrefClient crossref;
  final EuropePmcLinks links;
  final ClinicalTrialsLookup trials;

  Future<void> check(Iterable<ScreenedCandidate> candidates) async {
    for (final candidate in candidates.toList()) {
      if (!candidate.active) continue;
      await _crossref(candidate);
      if (!candidate.active) continue;
      await _links(candidate);
      await _trial(candidate);
    }
  }

  Future<void> _crossref(ScreenedCandidate candidate) async {
    final doi = candidate.item.doi;
    if (doi == null) return;
    try {
      final status = await crossref.lookup(doi);
      candidate.integrity['crossref'] = {
        'found': status.found,
        if (status.updatedBy.isNotEmpty) 'updated_by': status.updatedBy,
        if (status.updatesOthers.isNotEmpty) 'updates': status.updatesOthers,
      };
      if (status.isNotice) {
        candidate.drop('erratum_or_correction');
      } else if (status.removed) {
        candidate.drop('retracted_or_withdrawn');
      } else if (status.concern) {
        candidate.quarantine('expression_of_concern');
      }
    } on FetchException catch (error) {
      candidate.integrity['crossref'] = 'unavailable: ${error.message}';
    }
  }

  Future<void> _links(ScreenedCandidate candidate) async {
    final item = candidate.item;
    final pmid = item.pmid;
    if (item.nct != null || pmid == null) return;
    try {
      final numbers = await links.trialNumbers(pmid);
      candidate.integrity['europe_pmc_trials'] = numbers;
      if (numbers.length == 1) item.nct = numbers.single;
    } on FetchException catch (error) {
      candidate.integrity['europe_pmc_trials'] =
          'unavailable: ${error.message}';
    }
  }

  Future<void> _trial(ScreenedCandidate candidate) async {
    final item = candidate.item;
    final nct = item.nct;
    if (nct == null) return;
    try {
      final study = await trials.study(nct);
      if (study == null) {
        candidate.integrity['registry'] = {'nct': nct, 'found': false};
        if (item.source.adapter == AdapterKind.clinicalTrials) {
          candidate.quarantine('trial_not_found');
        } else {
          item.nct = null;
        }
        return;
      }
      candidate.integrity['registry'] = {
        'nct': nct,
        'found': true,
        'status': study.status,
      };
      item.registryMetadata = study.toRegistryMetadata();
      if (study.quarantined) {
        candidate.quarantine('trial_${study.status.toLowerCase()}');
      }
    } on FetchException catch (error) {
      candidate.integrity['registry'] = 'unavailable: ${error.message}';
    }
  }
}
