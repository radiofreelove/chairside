import 'package:chairside_core/chairside_core.dart';

final _nct = RegExp(r'\bNCT\d{8}\b', caseSensitive: false);
final _doi = RegExp(r'\b10\.\d{4,9}/[^\s"<>]+');
final _trailingPunctuation = RegExp(r'[.,;:)\]]+$');

/// The trial number and the DOI in [texts].
///
/// Each one is given only when it is the only one of its kind. A page about
/// two trials names neither, because nobody can tell which one it is about.
SourceIdentifiers identifiersIn(Iterable<String> texts) {
  final text = texts.join('\n');
  return SourceIdentifiers(nct: onlyTrialIn(text), doi: _onlyDoiIn(text));
}

/// The trial number in [text] when there is exactly one, or null.
String? onlyTrialIn(String text) {
  final numbers = {
    for (final match in _nct.allMatches(text)) match[0]!.toUpperCase(),
  };
  return numbers.length == 1 ? numbers.single : null;
}

String? _onlyDoiIn(String text) {
  final byNormalForm = {
    for (final match in _doi.allMatches(text))
      if (match[0]!.replaceFirst(_trailingPunctuation, '') case final doi)
        normalizeDoi(doi): doi,
  };
  return byNormalForm.length == 1 ? byNormalForm.values.single : null;
}

/// The link that always leads to the paper with this [doi].
String doiUrl(String doi) =>
    '${Uri(scheme: 'https', host: 'doi.org', path: '/$doi')}';
