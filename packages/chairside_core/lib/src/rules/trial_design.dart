import 'quantities.dart';
import 'source_record.dart';
import 'text.dart';

/// Whether people were assigned to their treatment at random.
///
/// The trial registry has the last word when it names an allocation. Otherwise
/// the label of the index counts, or what the source says about its own trial.
/// Trials that others did, or that are still to come, prove nothing here. The
/// same goes for records that a program split at random.
bool isRandomizedStudy(SourceRecord source) {
  final title = _cleanTitle(source.title);
  final affirmsRandomized =
      source.publicationTypes.any(_randomizedType.hasMatch) ||
      _Sentence(title).namesRandomizedTrial ||
      _sentencesOf(source.text)
          .any((it) => it.assignsAtRandom || it.callsItselfRandomized);
  if (source.registry case final registry? when registry.allocation != null) {
    if (registry.isRandomized &&
        _explicitlySingleArm.hasMatch('${source.title}\n${source.text}') &&
        !affirmsRandomized) {
      return false;
    }
    return registry.isRandomized;
  }
  return affirmsRandomized;
}

/// Every phase that the title, the index, the registry, or the text states for
/// this trial. Empty when none of them does.
Set<int> trialPhases(SourceRecord source) => {
  for (final phases in _statedPhases(source)) ...phases,
};

/// Whether one statement names both phases, as in `phase 2/3 trial`.
bool isCombinedPhase(SourceRecord source) =>
    _statedPhases(source).any((it) => it.contains(2) && it.contains(3));

/// Whether nothing suggests that this trial is an earlier one than phase 3.
///
/// Many large trials of supportive care have no phase at all, and they pass.
/// When no phase is stated, a passing mention of an earlier one is enough to
/// say no.
bool isLaterTrial(SourceRecord source) {
  final stated = _statedPhases(source);
  final phases = stated.isEmpty
      ? _phasesWhere((it) => it.isAtHand, _sentencesOf(source.text))
      : stated;
  return phases.every((it) => it.any((phase) => phase >= 3));
}

String _cleanTitle(String raw) =>
    _commentaryTitle.hasMatch(raw) ? '' : raw.replaceAll(_quotedSpan, '');

final _commentaryTitle = _anyCase(
  r'^\W*(?:commentary|editorial|viewpoint|perspective|opinion|comment|'
  r'correspondence)\s*:|'
  r'^\W*(?:(?:invited )?comment(?:s|ary)?|correspondence) on\b|'
  r'^\W*(?:(?:author )?reply (?:to|from)\b|authors?.? reply\b|in reply\b|'
  r'response to\b|re:)|'
  r'\bletter to the editor\b',
);
final _quotedSpan = RegExp('["\u201c][^"\u201d]+["\u201d]');
final _explicitlySingleArm = _anyCase(
  r'\bsingle-(?:arm|group)\b|\bno (?:control|comparison) group\b|'
  r'\bwithout a (?:control|comparison) group\b',
);
final _leadInPhaseCue = _anyCase(
  r'\b(?:lead-in|run-in|dose-escalation|expansion|part 1|stage 1|cohort)\b',
);

List<Set<int>> _statedPhases(SourceRecord source) {
  final title = _cleanTitle(source.title);
  final sentences = _sentencesOf(source.text);
  final own = _phasesWhere((it) => it.isThisTrial, sentences);
  final named = _phasesWhere((it) => it.isNamedTrial, sentences);
  final fromTitleAndTypes = [
    for (final text in [title, ...source.publicationTypes])
      for (final match in _phase.allMatches(normalizeClinicalText(text)))
        _phasesOf(match),
  ];
  final atHandInText = _phasesWhere((it) => it.isAtHand, sentences);
  final isEarlierLeadIn =
      fromTitleAndTypes.isEmpty &&
      own.isEmpty &&
      named.isEmpty &&
      atHandInText.isNotEmpty &&
      atHandInText.every((it) => it.every((phase) => phase < 3)) &&
      (_explicitlySingleArm.hasMatch(source.text) ||
          _leadInPhaseCue.hasMatch(source.text));
  if (isEarlierLeadIn) return atHandInText;
  return [
    ...fromTitleAndTypes,
    if (source.registry?.phaseNumbers case final phases? when phases.isNotEmpty)
      phases,
    // `This phase 3 trial` is clearer than `ALPHA was a phase 3 trial`, so the
    // second counts only without the first.
    ...own.isEmpty ? named : own,
  ];
}

List<Set<int>> _phasesWhere(
  bool Function(_Mention mention) isOwn,
  List<_Sentence> sentences,
) => [
  for (final sentence in sentences)
    for (final mention in sentence.mentionsOf(_phase))
      if (isOwn(mention)) _phasesOf(mention.match),
];

Set<int> _phasesOf(RegExpMatch match) => {
  for (final number in [match[1], match[2]])
    if (number != null)
      switch (number.toLowerCase()) {
        '1' || 'i' => 1,
        '2' || 'ii' => 2,
        '3' || 'iii' => 3,
        _ => 4,
      },
};

List<_Sentence> _sentencesOf(String text) => [
  for (final sentence in splitSentences(text)) _Sentence(sentence),
];

/// One sentence of a source, and what it says about its own trial.
final class _Sentence {
  _Sentence(String raw) : text = normalizeClinicalText(raw);

  final String text;

  /// Whether it is about a trial that came before, or that is still to come.
  late final bool isAboutAnotherTrial = _anotherTrial.hasMatch(text);

  Iterable<_Mention> mentionsOf(RegExp pattern) => [
    for (final match in pattern.allMatches(text)) _Mention(this, match),
  ];

  bool get namesRandomizedTrial =>
      mentionsOf(_randomized).any((it) => !it.isDenied && it.isAtHand);

  bool get callsItselfRandomized =>
      mentionsOf(_randomized)
          .any((it) => !it.isDenied && (it.isThisTrial || it.isNamedTrial));

  bool get assignsAtRandom =>
      !_split.hasMatch(text) &&
      mentionsOf(_assigning)
          .any((it) => !it.isDenied && !_elsewhere.hasMatch(it.before));
}

/// A phase or a word for random groups, with the words around it.
final class _Mention {
  _Mention(this.sentence, this.match)
    : before = textBefore(sentence.text, match.start),
      after = textAfter(sentence.text, match.end);

  final _Sentence sentence;
  final RegExpMatch match;
  final String before;
  final String after;

  bool get isDenied => _denied.hasMatch(before);

  /// As in `this phase 3 trial`.
  bool get isThisTrial => !_plural.hasMatch(after) && _this.hasMatch(before);

  /// As in `ALPHA was a phase 3 trial`.
  bool get isNamedTrial => isAtHand && _named.hasMatch(before);

  /// As in `the phase 3 ALPHA trial`, with no sign of another trial.
  bool get isAtHand =>
      !_plural.hasMatch(after) && !sentence.isAboutAnotherTrial;
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

final _randomizedType = _anyCase(r'^randomi[sz]ed controlled trial$');

const _step = '(IV|I{1,3}|[1-4])[abc]?';
final _phase = _anyCase(
  '\\bphases? ?$_step(?: ?(?:/|-|and|to) ?(?:phase ?)?$_step)?\\b',
);
final _randomized = _anyCase(r'(?<!\bmendelian )\brandomi[sz](?:ed|ation)\b');

/// Chance decides who gets what, as in `were randomly assigned to`.
final _assigning = _anyCase(
  r'\brandomly\b(?! (?:select|sampl|chose|pick))[^.;]{0,40}'
  r'\b(?:assign|allocat|divid|split|giv|put|plac|distribut|receiv|got)|'
  r'\b(?:assigned|allocated|divided|split|put|placed)\b'
  r'(?:(?!\b(?:not|rather|instead)\b)[^.;]){0,60}'
  r'\b(?:randomly|at random|by chance)\b'
  r'(?! (?:select|sampl|chose|pick))|'
  r'\b(?:were|was|been|be|are|we|and|underwent|patients|participants|people|'
  r'adults|women|men|children) (?:then |also |equally |adaptively )?'
  r'randomi[sz](?:ed|ation)\b'
  r'(?!,|(?: [\w-]+){0,4} (?:trial|stud|evidence|data|comparison))',
);

/// Something other than people is assigned, or people are assigned to the two
/// halves of a computer study.
final _split = _anyCase(
  r'\bvalidation\b|'
  r'\b(?:training|test|testing|derivation|discovery|held-?out) '
  r'(?:sets?|cohorts?|samples?|data(?:sets?)?|subsets?)\b|'
  r'\btraining \([^)]*\) and\b|'
  r'\b(?:data(?:sets?)?|images?|scans?|slides?|nodes?|lesions?|mice|rats|'
  r'animals?) (?:\([^)]*\) )?(?:were|was) (?:then )?'
  r'(?:randomly|assigned|allocated|divided|split)\b',
);
final _denied = _anyCase(
  r'(?:\b(?:not|no|never|neither|without|lack(?:s|ed|ing)?(?: of)?)'
  r'(?: (?:an?|the|any|been|yet|fully|truly|large))*[ -]|\bnon-)$',
);
final _elsewhere = _anyCase(
  r'\b(?:will|should|could|would|must|may|to)(?: be)? $|'
  r'\b(?:earlier|previous|prior|another|other|similar)\b(?: [\w-]+,?){0,4} '
  r'(?:trials?|stud(?:y|ies))\b',
);

/// The words that may stand between `this` and the phase, or the other way
/// round.
const _design =
    r'(?:phase (?:IV|I{1,3}|[1-4])[abc]?(?:[/-](?:IV|I{1,3}|[1-4])[abc]?)?|'
    r'randomi[sz]ed|open|open-?label|pilot|feasibility|(?:single|double|triple)-?(?:blind|masked)'
    r'(?:ed)?|placebo-?controlled|controlled|multi-?(?:cent(?:er|re)|national)|'
    r'inter-?national|global|(?:single|two|three)-?(?:arm|group|cent(?:er|re)|'
    r'stage)|non-?inferiority|superiority|prospective|parallel(?:-group)?|'
    r'investigator-(?:initiated|led)|academic|pragmatic|adaptive|seamless|'
    r'pivotal|confirmatory|large|first|clinical|non-?randomi[sz]ed|ongoing)';
const _designs = '(?:$_design(?:,| and|, and)? )*';
const _reportNoun = r'(?:analysis|results|readout|report|findings|outcomes)';
const _reportModifier =
    r'(?:(?:present|current|primary|final|prespecified|planned|updated|'
    r'first|second|third|interim|efficacy) ){0,2}';
final _this = _anyCase(
  '\\b(?:this|our|the (?:present|current)) $_designs\$|'
  '\\b(?:this|our|the) $_reportModifier$_reportNoun (?:of|from) '
  '(?:an? |the |this |our )?$_designs\$|'
  '\\bwe (?:did|ran|conducted|performed|carried out|undertook|report|present) '
  '(?:(?:the )?(?:\\w+ )?(?:results|analysis|findings|outcomes) '
  '(?:of|from) )?(?:an? |the )?$_designs\$',
);
final _named = _anyCase(
  '(?:^|: )(?:an? )?$_designs\$|\\b(?:was|is) an? (?:[\\w-]+,? )?$_designs\$',
);
final _plural = _anyCase(
  '^(?:,| and|, and)? ?$_designs(?:(?!trial|study)[\\w-]+ ){0,2}?'
  '(?:trials|studies|comparisons|evidence|data)\\b',
);

/// The sentence is about a trial that came before, or that is still to come.
final _anotherTrial = _anyCase(
  r'\b(?:need(?:ed|s)?|require[ds]?|warrant(?:s|ed)?|await(?:s|ed)?|planned|'
  r'plans|under ?way|ongoing|on-going|in progress|recruiting|enrolling|'
  r'upcoming|future|next|will|would|should|could|confirm(?:ed)? in|'
  r'initiated|begun|essential|further|support(?:s|ed|ing)?|led to|leads? to|leading to|justif(?:y|ies|ied)|'
  r'call(?:s|ed)? for|rationale|until|earlier|previous|prior|another|'
  r'other trials|emulat(?:e|ed|es|ing|ion)|hypothetical|mimic(?:s|ked)?)\b',
);

/// Whether [source] reports only a subgroup, post-hoc, exploratory, unplanned,
/// or early-cutoff (below 50 percent of planned events) analysis rather than
/// a primary or prespecified Phase 3 readout.
bool isRestrictedOrExploratoryAnalysis(SourceRecord source) {
  final title = normalizeClinicalText(source.title);
  final text = normalizeClinicalText(source.text);
  if (_restrictedTitle.hasMatch(title)) return true;
  if (_restrictedText.hasMatch(text)) return true;
  final hasFinal =
      _finalTitle.hasMatch(title) || _finalAnalysisSentence.hasMatch(text);
  for (final sentence in splitSentences('$title\n$text')) {
    if (hasFinal && _earlierInterimContext.hasMatch(sentence)) continue;
    for (final match in _eventFraction.allMatches(sentence)) {
      final percent = double.tryParse(match[1] ?? match[2] ?? match[3] ?? '');
      if (percent != null && percent < 50) return true;
    }
  }
  return false;
}

/// Whether [source] reports an interim analysis that has not been superseded
/// by a final analysis in the same record.
bool isInterimAnalysis(SourceRecord source) {
  final title = normalizeClinicalText(source.title);
  if (_finalTitle.hasMatch(title)) return false;
  if (_interimTitle.hasMatch(title)) return true;
  final sentences = [
    for (final sentence in splitSentences(normalizeClinicalText(source.text)))
      sentence,
  ];
  if (sentences.any(_finalAnalysisSentence.hasMatch)) return false;
  return sentences.any(
    (sentence) =>
        _interimAnalysisSentence.hasMatch(sentence) &&
        !_earlierInterimContext.hasMatch(sentence),
  );
}

final _restrictedTitle = _anyCase(
  r'\b(?:subgroup|subset|post[- ]hoc|exploratory|secondary|landmark) '
  r'(?:[\w-]+ ){0,2}?(?:analys[ie]s|results|findings|outcomes|report|cohort)\b|'
  r'\b(?:unplanned|ad[- ]hoc|futility) (?:interim )?(?:analys[ie]s|look)\b',
);
final _restrictedText = _anyCase(
  r'\b(?:this|the present|the current|our) (?:[\w-]+ ){0,2}?'
  r'(?:analys[ie]s|report|study) (?:was|is) (?:a )?'
  r'(?:post[- ]hoc|exploratory|subgroup|subset|unplanned|ad[- ]hoc|'
  r'secondary|retrospective|landmark)\b|'
  r'\b(?:in|at) (?:this|our|the) (?:post[- ]hoc|exploratory|subgroup|subset|'
  r'unplanned|ad[- ]hoc|secondary|futility) (?:[\w-]+ ){0,2}?'
  r'(?:analys[ie]s|interim|look|report|cohort)\b|'
  r'\b(?:here,? )?we (?:report|analyze|analyse|present|evaluate|examine|'
  r'focus on) (?:only|solely|exclusively) (?:the |on )?(?:\d[\d,]* )?'
  r'(?:patients|people|adults|women|men|participants|subgroup|subset)\b|'
  r'\b(?:was|is) (?:limited|restricted|confined) to '
  r'(?:patients|people|adults|women|men|participants) who '
  r'(?:remained|stayed|survived|completed|responded|were alive)\b|'
  r'\b(?:subgroup|subset) (?:analys[ie]s|report) of\b',
);
final _eventFraction = _anyCase(
  r'(\d+(?:\.\d+)?)% of (?:(?:the )?(?:planned|target|expected|required|'
  r'prespecified|total) )?(?:events|deaths|os events|pfs events|'
  r'information(?: fraction)?|maturity)\b|'
  r'\bat (\d+(?:\.\d+)?)% (?:data )?(?:maturity|information fraction)\b|'
  r'\binformation fraction (?:of|was) (\d+(?:\.\d+)?)%\b',
);
final _interimTitle = _anyCase(
  r'\binterim (?:analys[ie]s|results|readout|report|check|look)\b',
);
final _finalTitle = _anyCase(
  r'\bfinal (?:[\w-]+ ){0,2}?(?:analys[ie]s|results|readout|report)\b',
);
final _interimAnalysisSentence = _anyCase(
  r'\b(?:at|in|from|this|our|the) '
  r'(?:(?:prespecified|planned|first|second|third|updated|'
  r'protocol-specified|pre-specified) ){0,2}'
  r'interim (?:analys[ie]s|results|readout|report|check|look)\b',
);
final _finalAnalysisSentence = _anyCase(
  r'\b(?:at|in|from) (?:the|this|our) final (?:[\w-]+ ){0,2}?'
  r'(?:analys[ie]s|results|readout|report)\b|'
  r'\bthis (?:is|reports) the final\b',
);
final _earlierInterimContext = _anyCase(
  r'\b(?:earlier|prior|previous) interim\b|\bat the interim analysis,',
);
