import 'quantities.dart';

/// Whether the words before [position] in [sentence] say that what follows is
/// unknown or did not happen.
///
/// Doubt about the whole sentence, such as `it is not clear whether`, reaches
/// across a list. A plain `not` reaches only to the end of its own clause.
bool isDoubted(String sentence, int position) {
  final before = textBefore(
    sentence,
    position,
  ).replaceAll(_descriptiveClause, '').replaceAll(_closedConcession, '');
  final contrast = _contrast.allMatches(before).lastOrNull?.end ?? 0;
  if (_openQuestion.hasMatch(before.substring(contrast))) return true;
  final clause = _newClause.allMatches(before).lastOrNull?.end ?? 0;
  return _negation.hasMatch(before.substring(clause));
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

/// Words that describe a group and not a result, as in `who did not take it`.
final _descriptiveClause = _anyCase(
  r"\b(?:who|that) (?:did|do|were|are|had|have|was)(?: not|n't)[^,;]*",
);

/// A completed leading concession such as `Although it is not yet known...,`.
final _closedConcession = _anyCase(
  r'(?:^|[;:]\s*)(?:even )?(?:although|though|while|whereas)\b[^,;]*,\s*',
);
final _contrast = _anyCase(r'[;:]|\b(?:but|although|though|while|yet it)\b');

/// The start of a clause that an earlier `not` does not reach, as in `it did
/// not cause hair loss and helped people sleep`.
final _newClause = _anyCase(
  r'[;:]|\b(?:but|although|though|while|because|so)\b|, and\b|'
  r'\band (?:people|patients|women|men|adults|they|it|those|the|some|many|'
  r'(?:also )?(?:\w+ed|led|gave|kept|cut|made))\b',
);
final _openQuestion = _anyCase(
  r'\b(?:whether|unknown|unclear|uncertain|too (?:early|soon|small|short|few)|'
  r'(?:know|known|clear|see|seen|learn|tell|say|sure|unsure|ask(?:ed)?|'
  r'test(?:ed)?|check(?:ed)?|shown?|find out|determine) if|'
  r'not (?:yet )?(?:known|clear|certain|proven|shown|sure)|'
  r'(?:has|have|had|remains?) (?:yet )?to be (?:shown|proven|seen)|'
  r'(?:no|little|not enough) (?:\w+ )?(?:evidence|proof|signs?|data|'
  r'information))\b',
);
final _negation = _anyCase(
  r'\b(?:not|never|cannot|neither|nor|none|nobody|no one|failed to|fails to|'
  r"rather than|instead of|no (?:stud(?:y|ies)|trials?|research)|\w+n't)\b"
  r"(?:,? [\w'-]+){0,9},? ?$|"
  r'\bno(?: [\w-]+){0,2} $|'
  r'\bwithout(?: (?:an?|any|clear|proven|being|showing|proving)){0,2} $',
);
