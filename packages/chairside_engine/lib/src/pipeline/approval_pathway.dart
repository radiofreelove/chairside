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
  if (approvals.isEmpty) return true;
  final hasOtherSignals =
      _alsoOrTodayGranted.hasMatch(sentence) || _full.hasMatch(sentence);
  final leadingDate = !hasOtherSignals
      ? _leadingPastDate.firstMatch(sentence)
      : null;
  final hasLeadingPast =
      !hasOtherSignals &&
      (_startsInThePast.hasMatch(sentence) ||
          (leadingDate != null && int.parse(leadingDate[1]!) < year));
  return approvals.every((it) {
    final before = textBefore(sentence, it.start);
    final after = textAfter(sentence, it.end);
    if (_saysBefore.hasMatch(before) || _saysReplaced.hasMatch(after)) {
      return true;
    }
    if (hasLeadingPast) return true;
    if (_alsoOrTodayGranted.hasMatch(sentence)) return false;
    final yearBefore = _yearBeforeApproval.firstMatch(before);
    if (yearBefore != null && int.parse(yearBefore[1]!) < year) return true;
    final yearAfter = _yearAfterApproval.firstMatch(after);
    return yearAfter != null && int.parse(yearAfter[1]!) < year;
  });
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

final _early = _anyCase(
  r'\baccelerated approval\b'
  r'|\bconditional (?:(?:early|marketing|time-limited) )?'
  r'(?:authori[sz]ation|approval)\b'
  r'|\bconditionally (?:approved|authori[sz]ed)\b'
  r'|\bprovisional (?:(?:marketing )?(?:authori[sz]ation|approval)|'
  r'registration|consent)\b'
  r'|\bprovisionally (?:approved|authori[sz]ed|registered)\b'
  r'|\b(?:(?:marketing )?(?:authori[sz]ation|approval)|approved|'
  r'authori[sz]ed) under exceptional circumstances\b'
  r'|\bnotice of compliance with conditions\b'
  r'|\bNOC/c\b',
);
final _full = _anyCase(
  r'\b(?:regular|traditional|full) (?:marketing )?'
  r'(?:approval|authori[sz]ation|registration)\b'
  r'|\bstandard (?:marketing )?(?:authori[sz]ation|approval)\b',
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
  r'^[^.;]{0,80}? \b(?:convert(?:s|ed|ing)?|chang(?:e|ed|es|ing)|'
  r'switch(?:ed|es|ing)?|transition(?:ed|s|ing)?|upgrad(?:e|ed|es|ing)|'
  r'mov(?:e|ed|es|ing))\b[^.;]{0,40}? (?:in)?to (?:an? )?'
  r'(?:regular|traditional|full|standard)\b',
);
final _startsInThePast = _anyCase(r'^(?:previously|earlier|originally)\b');
final _alsoOrTodayGranted = _anyCase(
  r'\b(?:also|today) (?:granted|grants|approved|approves|gave)\b',
);

const _months =
    r'(?:january|february|march|april|may|june|july|august|september|'
    r'october|november|december)';
final _leadingPastDate = _anyCase(
  '^(?:in|on) (?:$_months(?: \\d{1,2},?)? )?(20\\d\\d)\\b,',
);
final _yearBeforeApproval = _anyCase(r'\b(20\d\d) $');
final _yearAfterApproval = _anyCase(
  r'^(?:(?![,;.]|\b(?:trials?|stud(?:y|ies)|cohorts?|readouts?|analys[ie]s|'
  r'data|began|started|opened|initiated|launched|enrolled|recruited)\b).){0,70}?'
  '\\bin (?:$_months )?(20\\d\\d)\\b',
);
