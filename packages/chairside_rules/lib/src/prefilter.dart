/// The human-study prefilter: drops candidates that are not patient news.
library;

import 'text.dart';

/// Why a candidate was dropped. The order is the order checks run in.
enum PrefilterReason {
  erratumOrCorrection('erratum_or_correction'),
  commentaryOrOpinion('commentary_or_opinion'),
  pressRelease('press_release'),
  hubOrRoundup('hub_or_roundup'),
  administrative('administrative'),
  hospitalPromotion('hospital_promotion'),
  epidemiologyScare('epidemiology_scare'),
  protocolWithoutResults('protocol_without_results'),
  animalOrCellLineOnly('animal_or_cell_line_only'),
  paywallTeaser('paywall_teaser');

  const PrefilterReason(this.id);

  /// The stable name stored with a dropped candidate.
  final String id;
}

/// A fetched item before any AI step.
final class Candidate {
  const Candidate({
    required this.url,
    required this.title,
    required this.publicText,
    this.publicationTypes = const [],
  });

  final String url;
  final String title;

  /// The text anyone can read without paying: an abstract, a public-domain
  /// page, or open-access text.
  final String publicText;

  /// PubMed publication types, when the source gives them (for example
  /// "Editorial" or "Published Erratum").
  final List<String> publicationTypes;
}

/// The result of the prefilter for one candidate.
final class PrefilterResult {
  const PrefilterResult.keep() : reason = null, matched = null;

  const PrefilterResult.drop(PrefilterReason this.reason, this.matched);

  /// Null when the candidate is kept.
  final PrefilterReason? reason;

  /// The words or signal that caused the drop.
  final String? matched;

  bool get kept => reason == null;
}

/// Public text shorter than this is a teaser, not something to summarize.
const int minimumPublicWords = 40;

RegExp _words(String pattern) =>
    RegExp('\\b(?:$pattern)\\b', caseSensitive: false);

final _erratumTitle = _words(
  r'errat(?:um|a)|corrigend(?:um|a)|correction to|correction:|'
  r'notice of retraction|retraction notice|retraction:|'
  r'expression of concern',
);
final _erratumStart = RegExp(r'^\s*correction\b', caseSensitive: false);

final _opinionTitle = RegExp(
  r'^\s*(?:commentary|editorial|opinion|viewpoint|perspective|letter|'
  r'in reply|reply|comment)\b|'
  r'\b(?:letter to the editor|invited commentary|editorial comment|'
  r'op-ed)\b',
  caseSensitive: false,
);

const _typeReasons = {
  'erratum': PrefilterReason.erratumOrCorrection,
  'published erratum': PrefilterReason.erratumOrCorrection,
  'retraction notice': PrefilterReason.erratumOrCorrection,
  'retraction of publication': PrefilterReason.erratumOrCorrection,
  'expression of concern': PrefilterReason.erratumOrCorrection,
  'comment': PrefilterReason.commentaryOrOpinion,
  'editorial': PrefilterReason.commentaryOrOpinion,
  'letter': PrefilterReason.commentaryOrOpinion,
  'news': PrefilterReason.commentaryOrOpinion,
  'newspaper article': PrefilterReason.commentaryOrOpinion,
  'interview': PrefilterReason.commentaryOrOpinion,
  'clinical trial protocol': PrefilterReason.protocolWithoutResults,
};

/// Hosts of commercial press wires.
const pressWireHosts = {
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

final _pressText = RegExp(
  r'\((?:nasdaq|nyse|otcqb|otcqx|tsx|lse)\s*:|'
  r'\bforward-looking statements\b|'
  r'\b(?:inc|corp|corporation|ltd|plc|therapeutics|pharmaceuticals|'
  r'biosciences|oncology)\.?,?\s+(?:\([^)]*\)\s+)?today announced\b',
  caseSensitive: false,
);

final _hubTitle = _words(
  r'round[\s-]?ups?|news roundup|highlights from|weekly digest|this week in|'
  r'top \d+|in brief|news briefs?|recap|approvals? (?:and|&) safety '
  r'notifications|resources for|a-z index|index of',
);
final _hubPath = RegExp(
  r'/(?:tags?|categor(?:y|ies)|topics?|archives?|search)(?:/|$)|'
  r'/index(?:\.html?)?$',
  caseSensitive: false,
);

final _adminTitle = _words(
  r'call for (?:abstracts|applications|nominations|papers)|'
  r'registration (?:is )?(?:now )?open|save the date|webinar|'
  r'(?:to|will) host|appoints?|appointed|names new|welcomes new|'
  r'board of directors|funding opportunit(?:y|ies)|grant program|'
  r'receives? (?:\S+\s+){0,3}grants?|awarded (?:\S+\s+){0,3}grants?|'
  r'job posting|'
  r'joins as|annual report|strategic plan|press conference|retires?',
);

final _promotionText = _words(
  r'(?:schedule|request|book) (?:an|your) appointment|call (?:us|today)|'
  r'our (?:hospital|clinic|center|centre|team|doctors|surgeons|specialists)|'
  r'ranked among|best hospitals?|ribbon[\s-]cutting|grand opening|'
  r'opens new|now offer(?:s|ing)|first in the region|first in (?:the )?state|'
  r'named (?:a )?top',
);

final _scareTitle = RegExp(
  r'\b(?:linked to|tied to|associated with|raises?|increases?|boosts?|'
  r'doubles?|triples?|ups)\b.{0,60}\b(?:cancer risk|risk of (?:\w+\s){0,3}'
  r'cancers?|cancer rates?)\b|'
  r'\b(?:causes?|could give you|may give you) cancer\b|'
  r'\bcancer[\s-]causing\b|\bcarcinogen(?:ic|s)?\b|'
  r'\bcancer rates? (?:are |is )?(?:rising|soaring|surging|skyrocketing)\b',
  caseSensitive: false,
);

final _protocolTitle = _words(
  r'study protocol|trial protocol|protocol for|rationale and design|'
  r'design and rationale|study design and methods|statistical analysis plan',
);

/// A title that labels itself a protocol, as in "EXAMPLE-1 Protocol: a
/// phase 3 trial".
final _protocolLabel = RegExp(r'\bprotocols?\s*:', caseSensitive: false);

/// Cochrane protocols open their abstract with this sentence.
final _protocolText = RegExp(
  r'^\s*this is a protocol for a (?:cochrane )?(?:systematic )?review',
  caseSensitive: false,
);

final _animalTerms = _words(
  r'mice|mouse|murine|rats?|rodents?|zebrafish|xenografts?|'
  r'in vitro|cell lines?|organoids?|canine|porcine|primates?|'
  r'animal models?|preclinical|in mice',
);
final _humanPreclinical = _words(
  r'humans?\s+(?:[a-z]+\s+){0,3}(?:cells?|cell lines?|xenografts?|'
  r'organoids?|tumou?r models?|tissues?)',
);
final _humanTerms = _words(
  r'patients?|participants?|people|persons?|adults?|children|women|men|'
  r'volunteers?|humans?|survivors?|phase (?:1|2|3|i|ii|iii)[abc]?|'
  r'clinical trials?',
);

final _paywallText = _words(
  r'subscribe to (?:read|continue)|subscribers only|for subscribers|'
  r'sign in to (?:read|continue)|log in to (?:read|continue)|'
  r'to continue reading|purchase (?:this )?(?:article|access)|'
  r'full text (?:is )?available (?:to|for) subscribers|'
  r'buy (?:this )?article',
);

/// Decides whether [candidate] is worth triage. Checks run in the order of
/// [PrefilterReason], and the first that matches gives the reason.
PrefilterResult prefilter(Candidate candidate) {
  final title = candidate.title;
  final text = candidate.publicText;
  final both = '$title\n$text';

  for (final type in candidate.publicationTypes) {
    if (_typeReasons[type.trim().toLowerCase()] ==
        PrefilterReason.erratumOrCorrection) {
      return PrefilterResult.drop(PrefilterReason.erratumOrCorrection, type);
    }
  }
  if (_firstMatch(_erratumTitle, title) ?? _firstMatch(_erratumStart, title)
      case final hit?) {
    return PrefilterResult.drop(PrefilterReason.erratumOrCorrection, hit);
  }
  for (final type in candidate.publicationTypes) {
    if (_typeReasons[type.trim().toLowerCase()] ==
        PrefilterReason.commentaryOrOpinion) {
      return PrefilterResult.drop(PrefilterReason.commentaryOrOpinion, type);
    }
  }
  if (_firstMatch(_opinionTitle, title) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.commentaryOrOpinion, hit);
  }
  final host = _host(candidate.url);
  if (host != null &&
      pressWireHosts.any((wire) => host == wire || host.endsWith('.$wire'))) {
    return PrefilterResult.drop(PrefilterReason.pressRelease, host);
  }
  if (_firstMatch(_pressText, both) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.pressRelease, hit);
  }
  if (_firstMatch(_hubTitle, title) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.hubOrRoundup, hit);
  }
  if (_path(candidate.url) case final path?) {
    if (_firstMatch(_hubPath, path) case final hit?) {
      return PrefilterResult.drop(PrefilterReason.hubOrRoundup, hit);
    }
  }
  if (_firstMatch(_adminTitle, title) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.administrative, hit);
  }
  if (_firstMatch(_promotionText, both) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.hospitalPromotion, hit);
  }
  if (_firstMatch(_scareTitle, title) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.epidemiologyScare, hit);
  }
  for (final type in candidate.publicationTypes) {
    if (_typeReasons[type.trim().toLowerCase()] ==
        PrefilterReason.protocolWithoutResults) {
      return PrefilterResult.drop(PrefilterReason.protocolWithoutResults, type);
    }
  }
  if (_firstMatch(_protocolTitle, title) ??
          _firstMatch(_protocolLabel, title) ??
          _firstMatch(_protocolText, text)
      case final hit?) {
    return PrefilterResult.drop(PrefilterReason.protocolWithoutResults, hit);
  }
  final humanCheckedText = blankOut(both, _humanPreclinical);
  if (_firstMatch(_animalTerms, both) case final hit?
      when !_humanTerms.hasMatch(humanCheckedText)) {
    return PrefilterResult.drop(PrefilterReason.animalOrCellLineOnly, hit);
  }
  if (_firstMatch(_paywallText, text) case final hit?) {
    return PrefilterResult.drop(PrefilterReason.paywallTeaser, hit);
  }
  final words = countWords(text);
  if (words < minimumPublicWords) {
    return PrefilterResult.drop(
      PrefilterReason.paywallTeaser,
      '$words words of public text',
    );
  }
  return const PrefilterResult.keep();
}

String? _firstMatch(RegExp pattern, String text) =>
    pattern.firstMatch(text)?[0];

String? _host(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  return host.startsWith('www.') ? host.substring(4) : host;
}

String? _path(String url) {
  final uri = Uri.tryParse(url);
  return uri == null || uri.path.isEmpty ? null : uri.path;
}
