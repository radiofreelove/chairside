import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../feed/story.dart';

/// One curated plain-English oncology study term bundled offline.
@immutable
class GlossaryTerm {
  GlossaryTerm({
    required this.term,
    required this.aliases,
    this.patterns = const <String>[],
    required this.definition,
    this.priority = 1,
  }) : _matchers = _compileMatchers(aliases, patterns);

  final String term;
  final List<String> aliases;
  final List<String> patterns;
  final String definition;

  /// Priority 1 marks specific oncology mechanisms, drug classes, biomarkers,
  /// endpoints, and toxicities; priority 2 marks general statistical or trial
  /// structure terms.
  final int priority;
  final List<RegExp> _matchers;

  static List<RegExp> _compileMatchers(
    List<String> aliases,
    List<String> patterns,
  ) {
    final compiled = <RegExp>[];
    for (final alias in aliases) {
      final trimmed = alias.trim();
      if (trimmed.isEmpty) continue;
      final escaped = RegExp.escape(trimmed);
      compiled.add(
        RegExp(
          '(?<![a-z0-9])$escaped(?![a-z0-9])',
          caseSensitive: false,
        ),
      );
    }
    for (final pattern in patterns) {
      final trimmed = pattern.trim();
      if (trimmed.isEmpty) continue;
      try {
        compiled.add(RegExp(trimmed, caseSensitive: false));
      } catch (_) {
        // Ignore malformed custom regex patterns cleanly.
      }
    }
    return List<RegExp>.unmodifiable(compiled);
  }

  /// Returns the earliest character index where this term matches [text],
  /// or null if it does not appear.
  int? firstMatchIndex(String text) {
    if (text.isEmpty) return null;
    int? earliest;
    for (final matcher in _matchers) {
      final match = matcher.firstMatch(text);
      if (match != null && (earliest == null || match.start < earliest)) {
        earliest = match.start;
      }
    }
    return earliest;
  }

  bool matchesText(String text) => firstMatchIndex(text) != null;

  factory GlossaryTerm.fromJson(Map<String, dynamic> json) {
    final rawTerm = json['term'];
    final rawDefinition = json['definition'];
    if (rawTerm is! String || rawTerm.trim().isEmpty) {
      throw const FormatException('Glossary term missing "term"');
    }
    if (rawDefinition is! String || rawDefinition.trim().isEmpty) {
      throw const FormatException('Glossary term missing "definition"');
    }

    final rawAliases = json['aliases'];
    final aliases = <String>[
      if (rawAliases is List<dynamic>)
        for (final item in rawAliases)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final rawPatterns = json['patterns'];
    final patterns = <String>[
      if (rawPatterns is List<dynamic>)
        for (final item in rawPatterns)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    final rawPriority = json['priority'];
    final parsedPriority =
        rawPriority is num ? rawPriority.toInt().clamp(1, 99) : 1;

    return GlossaryTerm(
      term: rawTerm.trim(),
      aliases: List<String>.unmodifiable(aliases),
      patterns: List<String>.unmodifiable(patterns),
      definition: rawDefinition.trim(),
      priority: parsedPriority,
    );
  }
}

/// 100% offline Plain-English Clinical Glossary loaded from bundled assets.
@immutable
class ClinicalGlossary {
  const ClinicalGlossary({required this.terms});

  static const String assetPath = 'assets/glossary/clinical_terms.json';
  static const ClinicalGlossary empty =
      ClinicalGlossary(terms: <GlossaryTerm>[]);

  final List<GlossaryTerm> terms;

  factory ClinicalGlossary.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected object in clinical_terms.json');
    }
    final rawTerms = decoded['terms'];
    if (rawTerms is! List<dynamic>) {
      throw const FormatException('Expected "terms" array in clinical_terms.json');
    }
    final parsed = <GlossaryTerm>[];
    final seen = <String>{};
    for (final item in rawTerms) {
      if (item is! Map<String, dynamic>) continue;
      try {
        final entry = GlossaryTerm.fromJson(item);
        final key = entry.term.toLowerCase();
        if (seen.add(key)) {
          parsed.add(entry);
        }
      } catch (_) {
        // Skip malformed individual term entries safely.
      }
    }
    return ClinicalGlossary(terms: List<GlossaryTerm>.unmodifiable(parsed));
  }

  static ClinicalGlossary? _cachedGlossary;

  static Future<ClinicalGlossary> loadFromBundle([AssetBundle? bundle]) {
    if (bundle == null && _cachedGlossary != null) {
      return SynchronousFuture<ClinicalGlossary>(_cachedGlossary!);
    }
    return _loadUncached(bundle);
  }

  static Future<ClinicalGlossary> _loadUncached([AssetBundle? bundle]) async {
    try {
      final activeBundle = bundle ?? rootBundle;
      final raw = await activeBundle.loadString(assetPath, cache: false);
      final parsed = ClinicalGlossary.fromJsonString(raw);
      if (bundle == null && parsed.terms.isNotEmpty) {
        _cachedGlossary = parsed;
      }
      return parsed;
    } catch (_) {
      return empty;
    }
  }

  /// Matches curated glossary terms against a single [Story]'s headline,
  /// plain-English takeaway, Layer 2 explanation, and study context.
  ///
  /// Sorted by [GlossaryTerm.priority] ascending (specific oncology terms
  /// first), then by earliest appearance in the story text.
  List<GlossaryTerm> matchStory(Story story) {
    if (terms.isEmpty) return const <GlossaryTerm>[];
    final corpus = <String>[
      story.headline,
      story.whyItMatters,
      story.layerTwoBody,
      story.studyContext,
    ].join('\n');

    final matched = <({GlossaryTerm term, int firstIndex})>[];
    final seen = <String>{};
    for (final entry in terms) {
      final idx = entry.firstMatchIndex(corpus);
      if (idx != null && seen.add(entry.term.toLowerCase())) {
        matched.add((term: entry, firstIndex: idx));
      }
    }
    matched.sort((a, b) {
      final byPriority = a.term.priority.compareTo(b.term.priority);
      if (byPriority != 0) return byPriority;
      return a.firstIndex.compareTo(b.firstIndex);
    });
    return List<GlossaryTerm>.unmodifiable(
      matched.map((item) => item.term),
    );
  }
}

final clinicalGlossaryProvider = FutureProvider<ClinicalGlossary>(
  (ref) => ClinicalGlossary.loadFromBundle(),
);

/// Calm expandable drawer displaying plain-English oncology study definitions.
///
/// When more than [defaultVisibleLimit] terms match, shows the top 4
/// prioritized terms first and provides a 52dp-minimum-height button to reveal
/// or collapse the remaining matched terms so Layer 2 stays scannable.
class PlainEnglishGlossaryDrawer extends StatefulWidget {
  const PlainEnglishGlossaryDrawer({
    super.key,
    required this.storyId,
    required this.terms,
  });

  static const int defaultVisibleLimit = 4;

  final String storyId;
  final List<GlossaryTerm> terms;

  @override
  State<PlainEnglishGlossaryDrawer> createState() =>
      _PlainEnglishGlossaryDrawerState();
}

class _PlainEnglishGlossaryDrawerState
    extends State<PlainEnglishGlossaryDrawer> {
  bool _expanded = false;
  bool _showAllTerms = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final totalCount = widget.terms.length;
    final label = 'Plain-English terms in this study ($totalCount)';
    final hasOverflow = totalCount > PlainEnglishGlossaryDrawer.defaultVisibleLimit;
    final visibleTerms = (!hasOverflow || _showAllTerms)
        ? widget.terms
        : widget.terms
            .take(PlainEnglishGlossaryDrawer.defaultVisibleLimit)
            .toList(growable: false);
    final borderColor = _focused
        ? tokens.amber
        : (_expanded ? tokens.sage : tokens.controlBorder);

    return Container(
      key: ValueKey<String>('glossary-well-${widget.storyId}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.well,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor,
          width: _focused ? 2.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            container: true,
            button: true,
            expanded: _expanded,
            child: InkWell(
              key: ValueKey<String>('glossary-toggle-${widget.storyId}'),
              onFocusChange: (focused) {
                if (_focused != focused) {
                  setState(() => _focused = focused);
                }
              },
              onTap: () {
                setState(() {
                  _expanded = !_expanded;
                  if (!_expanded) {
                    _showAllTerms = false;
                  }
                });
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          label,
                          style: TypographyScale.uiLabel(tokens).copyWith(
                            color: _expanded ? tokens.sage : tokens.primaryText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: _GlossaryChevronIcon(
                          color: _expanded ? tokens.sage : tokens.secondaryText,
                          pointUp: _expanded,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: Duration(milliseconds: reduceMotion ? 0 : 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: tokens.border,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (int i = 0; i < visibleTerms.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 12),
                              Semantics(
                                container: true,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      visibleTerms[i].term,
                                      style: TypographyScale.uiLabel(tokens)
                                          .copyWith(color: tokens.sage),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      visibleTerms[i].definition,
                                      style: TypographyScale.bodyLayerTwo(tokens)
                                          .copyWith(fontSize: 15.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (hasOverflow) ...<Widget>[
                              const SizedBox(height: 14),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 52,
                                  minWidth: 56,
                                ),
                                child: OutlinedButton(
                                  key: ValueKey<String>(
                                    'glossary-show-all-${widget.storyId}',
                                  ),
                                  onPressed: () {
                                    setState(
                                      () => _showAllTerms = !_showAllTerms,
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(56, 52),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    side: BorderSide(
                                      color: tokens.controlBorder,
                                    ),
                                    backgroundColor: tokens.card,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ).copyWith(
                                    side: CompanionTheme.focusAwareSide(
                                      tokens,
                                      tokens.controlBorder,
                                    ),
                                    animationDuration:
                                        reduceMotion ? Duration.zero : null,
                                  ),
                                  child: Text(
                                    _showAllTerms
                                        ? 'Show fewer terms'
                                        : 'Show all $totalCount terms',
                                    softWrap: true,
                                    textAlign: TextAlign.center,
                                    style:
                                        TypographyScale.uiLabel(tokens).copyWith(
                                      color: tokens.sage,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _GlossaryChevronIcon extends StatelessWidget {
  const _GlossaryChevronIcon({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: CustomPaint(
        painter: _GlossaryChevronPainter(color: color, pointUp: pointUp),
      ),
    );
  }
}

class _GlossaryChevronPainter extends CustomPainter {
  const _GlossaryChevronPainter({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(size.width * 0.15, size.height * 0.68)
        ..lineTo(size.width * 0.50, size.height * 0.32)
        ..lineTo(size.width * 0.85, size.height * 0.68);
    } else {
      path
        ..moveTo(size.width * 0.15, size.height * 0.34)
        ..lineTo(size.width * 0.50, size.height * 0.70)
        ..lineTo(size.width * 0.85, size.height * 0.34);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GlossaryChevronPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointUp != pointUp;
}
