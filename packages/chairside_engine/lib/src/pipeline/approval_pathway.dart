import 'package:chairside_core/chairside_core.dart';

/// The approval route in the words of the regulator that wrote [source].
///
/// An approval that rests on early results must never look like a full one. So
/// a notice that names both is about a full approval only when each early one
/// in it was given before. A model that [claimed] the early route has read the
/// notice another way, and then the early one counts.
ApprovalPathway approvalPathwayIn(
  SourceRecord source, {
  required ApprovalPathway claimed,
}) {
  final text = source.groundingText;
  final isFull = _full.hasMatch(text);
  if (!_early.hasMatch(text)) {
    return isFull ? ApprovalPathway.regular : ApprovalPathway.none;
  }
  final isReplaced =
      isFull &&
      claimed != ApprovalPathway.accelerated &&
      splitSentences(text).every(
        (sentence) => _namesOnlyPastOnes(sentence, source.publishedOn.year),
      );
  return isReplaced ? ApprovalPathway.regular : ApprovalPathway.accelerated;
}

/// Whether each early approval in [sentence] was given before the news of
/// [year].
bool _namesOnlyPastOnes(String sentence, int year) {
  final approvals = [..._early.allMatches(sentence)];
  if (approvals.length == 1 && _isAboutThePast(sentence, year)) return true;
  return approvals.every(
    (it) =>
        _saysBefore.hasMatch(textBefore(sentence, it.start)) ||
        _saysReplaced.hasMatch(textAfter(sentence, it.end)),
  );
}

bool _isAboutThePast(String sentence, int year) {
  if (_alsoOrTodayGranted.hasMatch(sentence)) return false;
  if (_startsInThePast.hasMatch(sentence)) return true;
  final years = [
    for (final match in _yearInWords.allMatches(sentence))
      if (!_trialStartBefore.hasMatch(textBefore(sentence, match.start)))
        int.parse(match[1]!),
  ];
  return years.isNotEmpty && years.every((it) => it < year);
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

final _early = _anyCase(
  r'\baccelerated approval\b'
  r'|\bconditional (?:marketing )?(?:authori[sz]ation|approval)\b'
  r'|\bnotice of compliance with conditions\b',
);
final _full = _anyCase(
  r'\b(?:regular|traditional|full) approval\b'
  r'|\bstandard marketing authori[sz]ation\b',
);

/// The words right before an early approval, as in `originally received` or
/// `converts the`.
final _saysBefore = _anyCase(
  r'\b(?:(?:previously|originally|initially|formerly|earlier|had)'
  r'(?: (?:already|been|received|granted|given|gained|won|obtained)){0,3}'
  r'|(?<!\b(?:the|an?|its) )first (?:received|granted|given|gained|won|'
  r'obtained)'
  r'|convert(?:s|ed|ing)?(?: from)?|conversion (?:of|from))'
  r'(?: (?:an?|the|its|this))? $',
);

/// The words after an early approval, as in `was converted to`.
final _saysReplaced = _anyCase(
  r'^[^.;]{0,80}? (?:in)?to (?:an? )?(?:regular|traditional|full|standard)\b',
);
final _startsInThePast = _anyCase(r'^(?:previously|earlier|originally)\b');
final _alsoOrTodayGranted = _anyCase(
  r'\b(?:also|today) (?:granted|grants|approved|approves|gave)\b',
);
final _trialStartBefore = _anyCase(
  r'\b(?:began|started|opened|initiated|launched|enrolled|recruited) $',
);

/// A year that is part of a date, and not a number of people.
final _yearInWords = _anyCase(
  r'\b(?:in|since|the|january|february|march|april|may|june|july|august|'
  r'september|october|november|december)(?: \d{1,2},)? (20\d\d)\b'
  r'(?! (?:people|patients|adults|participants|women|men|children|m[cg]g?)\b)',
);
