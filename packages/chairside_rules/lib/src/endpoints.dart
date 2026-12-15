/// Endpoint families and where a sentence mentions them.
library;

import 'text.dart';

/// The endpoint families numbers are attributed to.
enum EndpointFamily {
  os('OS', 'overall survival'),
  pfs('PFS', 'progression-free survival'),
  efs('EFS', 'event-free survival'),
  response('RESPONSE', 'response'),
  safetyAe('SAFETY_AE', 'side effects');

  const EndpointFamily(this.id, this.description);

  /// The name used in findings and the rules page.
  final String id;

  /// Plain words for messages.
  final String description;

  /// Whether this is a surrogate endpoint for the hope cap.
  bool get isSurrogate => this == pfs || this == response;
}

RegExp _i(String pattern) => RegExp(pattern, caseSensitive: false);

/// Patterns per family, in the order they are searched. Each family's
/// matches are blanked before the next is searched, so "progression-free
/// survival" is never also read as survival, and "alive without the cancer
/// returning" is event-free survival rather than overall survival.
final List<(EndpointFamily, List<RegExp>)> _patterns = [
  (
    EndpointFamily.efs,
    [
      _i(
        r'\b(?:event|disease|relapse|recurrence|metastasis|invasive disease|'
        r'distant (?:disease|recurrence|metastasis))[\s-]free survival\b',
      ),
      RegExp(r'\b(?:EFS|DFS|RFS|iDFS|IDFS|MFS|DMFS)\b'),
      _i(r'\b(?:recurrence|relapse|an event) or death\b'),
      _i(
        r'\balive (?:and )?(?:without|free of) (?:the |their |any )?'
        r'(?:cancer|disease)\b',
      ),
      _i(
        r'\bwithout (?:the |their |any )?(?:cancer|disease) '
        r'(?:returning|coming back|recurring)\b',
      ),
      _i(r'\b(?:cancer|disease) (?:returning|coming back|recurrence)\b'),
      _i(r'\brecurrences?\b|\brelapses?\b'),
    ],
  ),
  (
    EndpointFamily.pfs,
    [
      _i(r'\bprogression[\s-]free survival\b|\btime to progression\b'),
      RegExp(r'\b(?:PFS|rPFS|TTP)\b'),
      _i(r'\b(?:disease |cancer )?progression or death\b'),
      _i(
        r'\b(?:without|before) (?:the |their |its )?(?:cancer|tumou?rs?|'
        r'disease) (?:growing|grew|getting worse|got worse|progressing|'
        r'progressed|spreading|spread)\b',
      ),
      _i(
        r'\bslow(?:ed|s|ing)?\s+(?:the\s+)?(?:\w+\s+){0,2}(?:cancer|tumou?r|'
        r'disease)\s+growth\b',
      ),
      _i(
        r'\bkept (?:the )?(?:cancer|tumou?rs?|disease) from '
        r'(?:growing|getting worse|spreading)\b',
      ),
      _i(r'\b(?:delay(?:ed|s)? (?:cancer |disease )?)?progression\b'),
    ],
  ),
  (
    EndpointFamily.os,
    [
      _i(r'\boverall survival\b|\bmedian survival\b|\bsurvival benefit\b'),
      RegExp(r'\bOS\b'),
      _i(r'\b(?:live|lived|living|survived?)\s+(?:\w+\s+){0,2}longer\b'),
      _i(r'\brisk of (?:death|dying)\b|\bdeaths?\b|\bdied\b|\balive\b'),
      _i(r'\bsurvival\b'),
    ],
  ),
  (
    EndpointFamily.response,
    [
      _i(
        r'\b(?:overall |objective |complete |partial |pathologic(?:al)? '
        r'complete |major molecular |hematologic )?respon(?:se|ses|ded|d)\b',
      ),
      RegExp(r'\b(?:ORR|pCR|MRD)\b'),
      _i(r'\bremissions?\b|\bshr[ai]nk\w*\b|\bshrunk\b|\bshrinkage\b'),
    ],
  ),
  (
    EndpointFamily.safetyAe,
    [
      _i(
        r'\bside effects?\b|\badverse (?:events?|reactions?|effects?)\b|'
        r'\btoxicit(?:y|ies)\b|\bsafety\b|\bgrade [3-5]\b',
      ),
      RegExp(r'\b(?:AEs?|TEAEs?|SAEs?|irAEs?)\b'),
    ],
  ),
];

/// One mention of an endpoint family.
typedef EndpointMention = ({EndpointFamily family, int start, int end});

/// Every endpoint mention in [sentence], in order of position.
List<EndpointMention> endpointMentions(String sentence) {
  var text = sentence;
  final mentions = <EndpointMention>[];
  for (final (family, patterns) in _patterns) {
    for (final pattern in patterns) {
      for (final match in pattern.allMatches(text)) {
        mentions.add((family: family, start: match.start, end: match.end));
      }
      text = blankOut(text, pattern);
    }
  }
  mentions.sort((a, b) => a.start.compareTo(b.start));
  return mentions;
}

/// The family a number at [position] in a sentence belongs to: the nearest
/// mention before it, or failing that the nearest after it. Null when the
/// sentence mentions no endpoint.
EndpointFamily? familyAt(List<EndpointMention> mentions, int position) {
  EndpointMention? before;
  EndpointMention? after;
  for (final mention in mentions) {
    if (mention.end <= position) {
      before = mention;
    } else if (mention.start > position) {
      after ??= mention;
    } else {
      return mention.family;
    }
  }
  return (before ?? after)?.family;
}
