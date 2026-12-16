/// A fresh look at a story's source after it was drafted: by the publish job
/// just before signing, and by the weekly retraction sweep after it is
/// published.
library;

import '../net/safe_fetch.dart';
import 'integrity.dart';

/// What a fresh look at a source found.
final class SourceRecheck {
  const SourceRecheck({this.reasons = const [], this.unavailable = const []});

  /// Each thing found that should stop or flag the story, in plain words.
  final List<String> reasons;

  /// Each service that could not be reached, with the error.
  final List<String> unavailable;

  /// Nothing was found against the source (some checks may not have run).
  bool get clear => reasons.isEmpty;
}

/// Checks a DOI against Crossref (retractions, withdrawals, removals and
/// expressions of concern, including the Retraction Watch data Crossref
/// carries) and a trial against ClinicalTrials.gov (terminated, withdrawn,
/// suspended or gone).
final class SourceRechecker {
  SourceRechecker({required this.crossref, required this.trials});

  final CrossrefClient crossref;
  final ClinicalTrialsLookup trials;

  Future<SourceRecheck> check({String? doi, String? nct}) async {
    final reasons = <String>[];
    final unavailable = <String>[];
    if (doi != null) {
      try {
        final status = await crossref.lookup(doi);
        for (final type in status.updatedBy.toSet()) {
          if (status.removed && _removing.contains(type) ||
              status.concern && type == 'expression_of_concern') {
            reasons.add(
              'Crossref lists ${_article(type)} ${type.replaceAll('_', ' ')} '
              'for DOI $doi',
            );
          }
        }
        if (status.isNotice) {
          reasons.add('DOI $doi is itself a correction or retraction notice');
        }
      } on FetchException catch (error) {
        unavailable.add('Crossref: ${error.message}');
      }
    }
    if (nct != null) {
      try {
        final study = await trials.study(nct);
        if (study == null) {
          reasons.add('ClinicalTrials.gov no longer has record $nct');
        } else if (study.quarantined) {
          reasons.add(
            'ClinicalTrials.gov now lists trial $nct as '
            '${study.status.toLowerCase()}',
          );
        }
      } on FetchException catch (error) {
        unavailable.add('ClinicalTrials.gov: ${error.message}');
      }
    }
    return SourceRecheck(reasons: reasons, unavailable: unavailable);
  }
}

const _removing = {'retraction', 'partial_retraction', 'withdrawal', 'removal'};

String _article(String type) => type.startsWith(RegExp('[aeiou]')) ? 'an' : 'a';
