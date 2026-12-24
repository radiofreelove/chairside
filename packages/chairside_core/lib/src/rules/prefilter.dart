import 'findings.dart';
import 'source_record.dart';
import 'text.dart';

/// Hosts that carry paid press releases.
const blockedPressWireHosts = {
  'prnewswire.com',
  'businesswire.com',
  'globenewswire.com',
  'accesswire.com',
  'newswire.ca',
  'einpresswire.com',
  'prweb.com',
  'newsfilecorp.com',
  'newsdirect.com',
};

/// The fewest public words a record needs.
const minPublicWords = 40;

/// Runs the ten checks that throw out a record before any model sees it.
List<Finding> checkPrefilter(SourceRecord source) => [
  for (final check in _checks)
    if (check.excerpt(source) case final excerpt?)
      Finding(check.id, check.message, excerpt: excerpt),
];

/// Whether [url] belongs to a press-release wire.
bool isBlockedPressWire(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return blockedPressWireHosts.any(
    (blocked) => host == blocked || host.endsWith('.$blocked'),
  );
}

typedef _Excerpt = String? Function(SourceRecord source);

final _checks = <({RuleId id, _Excerpt excerpt, String message})>[
  (
    id: RuleId.prefilterErratumOrCorrection,
    excerpt: (source) =>
        _type(source, _noticeTypes) ?? _find(_noticeTitle, source.title),
    message: 'This is a correction or retraction notice, not a finding.',
  ),
  (
    id: RuleId.prefilterCommentaryOrOpinion,
    excerpt: (source) =>
        _type(source, _opinionTypes) ?? _find(_opinionTitle, source.title),
    message: 'This is commentary, not a finding.',
  ),
  (
    id: RuleId.prefilterPressRelease,
    excerpt: _pressRelease,
    message: 'This is commercial press-release copy.',
  ),
  (
    id: RuleId.prefilterHubOrRoundup,
    excerpt: (source) => _find(_roundupTitle, source.title),
    message: 'This page covers several findings.',
  ),
  (
    id: RuleId.prefilterAdministrative,
    excerpt: (source) => _find(_administrativeTitle, source.title),
    message: 'This is about staffing, meetings, money, or process.',
  ),
  (
    id: RuleId.prefilterHospitalPromotion,
    excerpt: (source) => _find(_promotion, '${source.title}\n${source.text}'),
    message: 'This promotes a hospital or clinic.',
  ),
  (
    id: RuleId.prefilterEpidemiologyScare,
    excerpt: (source) => source.isRegulator
        ? null
        : _find(_scare, '${source.title}\n${_subjectOf(source)}'),
    message: 'This is about what may cause cancer, not about care.',
  ),
  (
    id: RuleId.prefilterProtocolWithoutResults,
    excerpt: _protocol,
    message: 'This study has no results yet.',
  ),
  (
    id: RuleId.prefilterAnimalOrCellLineOnly,
    excerpt: _laboratoryOnly,
    message: 'This study was done only in animals or in a laboratory.',
  ),
  (
    id: RuleId.prefilterPaywallTeaser,
    excerpt: _paywall,
    message: 'There is not enough public text to check a story against.',
  ),
];

const _noticeTypes = {
  'published erratum',
  'retraction notice',
  'retraction of publication',
  'retracted publication',
  'expression of concern',
  'corrected and republished article',
};
final _noticeTitle = _anyCase(
  r'^\W*(?:erratum|corrigendum|errata|addendum)\b|'
  r'^\W*(?:author |publisher )?corrections?(?: to\b|:)|'
  r'^\W*(?:retraction|retracted|withdrawn|withdrawal)(?: note| notice)?:|'
  r'^\W*expressions? of concern\b',
);

const _opinionTypes = {
  'comment',
  'editorial',
  'letter',
  'news',
  'newspaper article',
  'interview',
  'biography',
  'personal narrative',
  'introductory journal article',
};
final _opinionTitle = _anyCase(
  r'^\W*(?:commentary|editorial|viewpoint|perspective|opinion|comment|'
  r'correspondence)\s*:|'
  r'^\W*(?:(?:invited )?comment(?:s|ary)?|correspondence) on\b|'
  r'^\W*(?:(?:author )?reply (?:to|from)\b|authors?.? reply\b|in reply\b|'
  r'response to\b|re:)|'
  r'\bletter to the editor\b',
);

final _wireText = _anyCase(
  r'\bpr ?newswire\b|\bbusiness ?wire\b|\bglobe ?newswire\b|\baccesswire\b|'
  r'\(\s*(?:nasdaq|nyse|nyse american|amex|tsxv?|lse|otcqb|otcqx|euronext)'
  r'(?: [a-z]+)?\s*:\s*[a-z.]{1,6}\s*\)|'
  r'\bforward-looking statements?\b',
);
final _todayAnnounced = _anyCase(r'\btoday announced\b|\bannounced today\b');

String? _pressRelease(SourceRecord source) {
  if (isBlockedPressWire(source.url)) return Uri.parse(source.url).host;
  final text = '${source.title}\n${source.text}';
  return _find(_wireText, text) ??
      // Agencies announce their own decisions in these words.
      (source.isRegulator || source.sourceId.startsWith('nci_')
          ? null
          : _find(_todayAnnounced, text));
}

final _roundupTitle = _anyCase(
  r'\bround-?up\b|\bthis (?:week|month) in\b|\b(?:year|month|week) in review\b|'
  r'\bhighlights (?:from|of)\b|\bmeeting highlights\b|'
  r'\bin case you missed it\b|\btop (?:\w+ ){0,3}(?:stories|news|advances)\b|'
  r'\bapproval notifications\b|\bnews digest\b|\bnewsletter\b|'
  r'\bnews and updates\b|\bresearch in brief\b',
);

final _administrativeTitle = _anyCase(
  r'\b(?:names?|appoints?|welcomes|selects|hires) (?:\S+ ){0,5}'
  r'(?:director|chief|president|commissioner|chair|dean|head|leader)\b|'
  r'\bappointed\b|\bsteps down\b|\bretires\b|'
  r'\b(?:public )?workshops?\b|\bwebinars?\b|\bsymposium\b|\blistening session\b|'
  r'\badvisory committee meeting\b|\bmeeting announcement\b|\btown hall\b|'
  r'\bfunding opportunit(?:y|ies)\b|\brequests? for (?:applications?|proposals?|'
  r'information|comments?)\b|\bcall for (?:papers|abstracts|proposals|'
  r'applications|evidence)\b|\bgrants?\b(?= (?:awarded|available|program))|'
  r'\bfor cancer grants\b|\b(?:draft )?guidance for industry\b|'
  r'\bfiscal year\b|\bbudget\b|\bjob openings?\b|\bcareers\b|'
  r'\bpublic comments?\b|\bfederal register\b|\bworkforce\b|\baward winners?\b',
);

final _promotion = _anyCase(
  r'\bopens? (?:an? |its )?(?:new |state-of-the-art )+(?:\w+ ){0,3}'
  r'(?:cent(?:er|re)|clinic|hospital|wing|unit)\b|'
  r'\b(?:schedule|book|request) (?:an|your) appointment\b|'
  r'\bbest hospitals\b|\btop-ranked\b|\bnationally ranked\b|\branked (?:#|no\.? ?)'
  r'?1\b|\bmagnet (?:status|designation|recognition)\b|'
  r'\bfirst (?:hospital|center|centre|clinic) in the (?:\w+ )?'
  r'(?:region|state|area|country|city)\b|'
  r'\bnow offer(?:s|ing) (?:\w+ ){0,4}(?:at|in) our\b|\bour (?:award-winning|'
  r'world-class|expert) (?:team|surgeons|doctors)\b',
);

final _scare = _anyCase(
  r'\bcauses? (?:\w+ ){0,2}cancers?\b|\bcancer-causing\b|\bcarcinogen(?:s|ic)?\b|'
  r'\b(?:linked to|associated with|tied to|raises?|increases?|boosts?)'
  r' (?:an? |the )?(?:(?:higher|increased|greater|elevated|raised) )?'
  r'risks? of (?:developing |getting )?(?:\w+ ){0,2}cancers?'
  r'(?! (?:recurrences?|relapses?|progression|metastas[ie]s|deaths?|mortality|'
  r'returning)\b)\b',
);

/// How many words at the top of a public page say what the page is about.
const _openingWords = 100;

/// The text that shows what [source] is about.
///
/// A whole abstract is about one study. A long page can mention the causes of
/// cancer in passing, so only its opening counts.
String _subjectOf(SourceRecord source) =>
    source.licenseTier == LicenseTier.abstractOnly
    ? source.text
    : wordsIn(source.text).take(_openingWords).join(' ');

final _protocolTitle = _anyCase(
  r'\bprotocol\b|\brationale and design\b|\b(?:study|trial) design\b|'
  r'\btrials? in progress\b',
);
final _futureStudy = _anyCase(
  r'\bwill (?:be )?(?:randomi[sz]ed?|enroll?(?:ed)?|recruit(?:ed)?|'
  r'assess(?:ed)?|include|receive|compare|evaluate)\b',
);

/// People are still to join, so there can be no results yet, even when the
/// text mentions those of an earlier trial.
final _futurePeople = _anyCase(
  r'\bwill (?:enroll?|recruit|be (?:enroll?ed|recruited|randomi[sz]ed))\b|'
  r'\b(?:trial|study) (?:that |which )?will be (?:performed|conducted|'
  r'carried out|done)\b',
);
final _hasResults = _anyCase(
  r'\bresults?\b|\bwere randomi[sz]ed\b|\bwas (?:significantly )?(?:higher|'
  r'lower|longer|shorter|improved)\b|\bhazard ratio\b|\bfindings\b|'
  r'\bmedian follow-up\b',
);

final _isProtocol = _anyCase(r'\bthis is a protocol for\b');

String? _protocol(SourceRecord source) {
  if (_find(_protocolTitle, source.title) case final found?) return found;
  for (final pattern in [_isProtocol, _futurePeople]) {
    if (_find(pattern, source.text) case final found?) return found;
  }
  final planned = _find(_futureStudy, source.text);
  return planned != null && !_hasResults.hasMatch(source.text) ? planned : null;
}

final _laboratory = _anyCase(
  r'\bmice\b|\bmouse\b|\bmurine\b|\brats?\b|\bzebrafish\b|\bxenografts?\b|'
  r'\bin vitro\b|\bcell lines?\b|\borganoids?\b|\bprimates?\b|\bcanine\b',
);
final _people = _anyCase(
  r'\bpatients?\b|\bparticipants?\b|\badults?\b|\bwomen\b|\bmen\b|\bpeople\b|'
  r'\bchildren\b|\bvolunteers?\b|\bsurvivors?\b|\bcaregivers?\b|'
  r'\bclinical trials?\b|\bphase (?:[1-4]|I{1,3}|IV)\b',
);
final _patientDerived = _anyCase(r'\bpatient-derived\b');

String? _laboratoryOnly(SourceRecord source) {
  final text = '${source.title}\n${source.text}'.replaceAll(
    _patientDerived,
    '',
  );
  return _people.hasMatch(text) ? null : _find(_laboratory, text);
}

final _subscription = _anyCase(
  r'\bsubscribe (?:now )?to (?:continue|read|access|view|unlock)\b|'
  r'\bsubscribers? only\b|\bavailable to subscribers\b|'
  r'\b(?:log|sign) in to (?:continue|read|access|view)\b|'
  r'\bpurchase (?:access|this article|the full)\b|\bbuy (?:this )?article\b|'
  r'\baccess through your institution\b|\bto continue reading\b|'
  r'\bget (?:full )?access to (?:this|the full) article\b',
);

String? _paywall(SourceRecord source) {
  if (_find(_subscription, source.text) case final found?) return found;
  final words = countWords(source.text);
  return words < minPublicWords ? '$words words' : null;
}

String? _type(SourceRecord source, Set<String> blocked) {
  for (final type in source.publicationTypes) {
    if (blocked.contains(type.toLowerCase())) return type;
  }
  return null;
}

String? _find(RegExp pattern, String text) => pattern.firstMatch(text)?[0];

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);
