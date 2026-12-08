import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../feed/story.dart';

/// One curated plain-English oncology study term bundled offline.
@immutable
class GlossaryTerm {
  GlossaryTerm({
    required this.term,
    required this.aliases,
    this.patterns = const <String>[],
    required this.definition,
  }) : _matchers = _compileMatchers(aliases, patterns);

  final String term;
  final List<String> aliases;
  final List<String> patterns;
  final String definition;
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

  bool matchesText(String text) {
    if (text.isEmpty) return false;
    for (final matcher in _matchers) {
      if (matcher.hasMatch(text)) {
        return true;
      }
    }
    return false;
  }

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

    return GlossaryTerm(
      term: rawTerm.trim(),
      aliases: List<String>.unmodifiable(aliases),
      patterns: List<String>.unmodifiable(patterns),
      definition: rawDefinition.trim(),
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
  List<GlossaryTerm> matchStory(Story story) {
    if (terms.isEmpty) return const <GlossaryTerm>[];
    final corpus = <String>[
      story.headline,
      story.whyItMatters,
      story.layerTwoBody,
      story.studyContext,
    ].join('\n');

    final matched = <GlossaryTerm>[];
    final seen = <String>{};
    for (final entry in terms) {
      if (entry.matchesText(corpus) && seen.add(entry.term.toLowerCase())) {
        matched.add(entry);
      }
    }
    return List<GlossaryTerm>.unmodifiable(matched);
  }
}

final clinicalGlossaryProvider = FutureProvider<ClinicalGlossary>(
  (ref) => ClinicalGlossary.loadFromBundle(),
);
