import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../enums/wire_enums.dart';
import '../rules/source_record.dart';
import 'calendar_date.dart';
import 'edition_format_exception.dart';
import 'json_object.dart';
import 'wire_patterns.dart';

/// How a source is read.
enum SourceAdapter {
  /// The FDA's table of oncology approvals.
  fdaApprovalsTable('fda_approvals_table'),

  /// An RSS 2.0 or Atom feed.
  rss('rss'),

  /// The GOV.UK search API.
  govukSearch('govuk_search'),

  /// PubMed E-utilities.
  pubmed('pubmed'),

  /// The Europe PMC search API.
  europePmc('europe_pmc'),

  /// The ClinicalTrials.gov API, version 2.
  clinicalTrials('clinical_trials');

  const SourceAdapter(this.wire);

  /// The value in the registry.
  final String wire;

  /// The adapter for [wire], or null when there is none.
  static SourceAdapter? tryParse(String wire) =>
      values.firstWhereOrNull((adapter) => adapter.wire == wire);
}

/// One public source that Chairside reads, with the terms that allow it.
@immutable
final class SourceConfig {
  SourceConfig._fromJson(JsonObject json)
    : id = json.text('id'),
      name = json.text('name'),
      publisher = json.optionalText('publisher'),
      enabled = json.flag('enabled'),
      authority = json.choice('authority', SourceAuthority.tryParse),
      licenseTier = json.choice('license_tier', LicenseTier.tryParse),
      adapter = json.choice('adapter', SourceAdapter.tryParse),
      endpoint = Uri.parse(_httpsUrl(json, 'endpoint')),
      jurisdiction = json.choice('jurisdiction', Jurisdiction.tryParse),
      isRegulator = json.flag('is_regulator'),
      maxItems = _between(json, 'max_items', 1, 100),
      windowDays = json.raw['window_days'] == null
          ? null
          : _between(json, 'window_days', 1, 90),
      fetchItemPages = json.flag('fetch_item_pages'),
      requireOncologyTerms = json.flag('require_oncology_terms'),
      maxTextCharacters = _between(json, 'max_text_chars', 1000, 12000),
      minSpacing = Duration(
        milliseconds: _between(json, 'min_spacing_ms', 100, 10000),
      ),
      query = json.optionalText('query'),
      parameters = _parameters(json),
      credit = json.optionalText('credit'),
      termsUrl = _httpsUrl(json, 'terms_url'),
      termsSummary = json.text('terms_summary'),
      termsCheckedOn = json.date('terms_checked_on') {
    if (!_id.hasMatch(id)) json.fail('id', 'not a lowercase id');
    if (fetchItemPages && licenseTier == LicenseTier.abstractOnly) {
      json.fail(
        'fetch_item_pages',
        'the terms of an abstract-only source do not allow this',
      );
    }
  }

  static final _id = RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$');

  static String _httpsUrl(JsonObject json, String key) {
    final value = json.text(key);
    if (!isPlainHttpsUrl(value)) json.fail(key, 'not a plain https link');
    return value;
  }

  static int _between(JsonObject json, String key, int low, int high) {
    final value = json.count(key);
    if (value < low || value > high) {
      json.fail(key, 'not between $low and $high');
    }
    return value;
  }

  static Map<String, String> _parameters(JsonObject json) {
    if (json.raw['parameters'] == null) return const {};
    final object = json.object('parameters');
    return Map.unmodifiable({
      for (final key in object.raw.keys) key: object.text(key),
    });
  }

  /// The id used in the private database and in alerts.
  final String id;

  /// The name that readers see on the website.
  final String name;

  /// Who publishes it, or null when each record names its own journal.
  final String? publisher;

  /// Whether the daily run reads it.
  final bool enabled;

  /// How much weight the publisher carries.
  final SourceAuthority authority;

  /// What the terms allow Chairside to read and keep.
  final LicenseTier licenseTier;

  /// How it is read.
  final SourceAdapter adapter;

  /// The address of the feed, page, or API.
  final Uri endpoint;

  /// Where its decisions apply.
  final Jurisdiction jurisdiction;

  /// Whether the publisher is a medicines regulator.
  final bool isRegulator;

  /// The most items that one run reads.
  final int maxItems;

  /// How many days back a query looks, or null when the feed decides.
  final int? windowDays;

  /// Whether the page behind each item may be opened.
  final bool fetchItemPages;

  /// Whether an item must mention cancer to be kept.
  final bool requireOncologyTerms;

  /// The most characters of an item that are kept.
  final int maxTextCharacters;

  /// The shortest pause between two requests to the same host.
  final Duration minSpacing;

  /// The query or filter, in the source's own language.
  final String? query;

  /// Extra query parameters.
  final Map<String, String> parameters;

  /// The credit that the terms ask for, or null.
  final String? credit;

  /// The address of the reuse terms.
  final String termsUrl;

  /// The reuse terms in one or two sentences.
  final String termsSummary;

  /// When a person or agent last read the terms.
  final CalendarDate termsCheckedOn;

  /// The place whose medicines regulator this is, or null.
  Jurisdiction? get regulator => isRegulator ? jurisdiction : null;
}

/// Every source that Chairside may read, from `config/sources.json`.
@immutable
final class SourceRegistry {
  const SourceRegistry._({
    required this.checkedOn,
    required this.oncologyTerms,
    required this.blockedHosts,
    required this.sources,
  });

  /// Reads the text of the registry.
  ///
  /// Throws an [EditionFormatException] when anything is missing. A source
  /// without its reuse terms stops the whole pipeline.
  factory SourceRegistry.parse(String text) {
    final Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      throw const EditionFormatException('', 'not JSON');
    }
    final json = JsonObject.of(value)
      ..constantText('format', 'chairside.sources')
      ..constantInteger('version', 1);
    final RegExp oncologyTerms;
    try {
      oncologyTerms = RegExp(
        json.text('oncology_terms_pattern'),
        caseSensitive: false,
      );
    } on FormatException {
      json.fail('oncology_terms_pattern', 'not a regular expression');
    }
    final ids = <String>{};
    final sources = <SourceConfig>[];
    for (final item in json.objects('sources')) {
      final source = SourceConfig._fromJson(item);
      if (!ids.add(source.id)) item.fail('id', 'repeated');
      sources.add(source);
    }
    if (sources.isEmpty) json.fail('sources', 'empty');
    return SourceRegistry._(
      checkedOn: json.date('checked_on'),
      oncologyTerms: oncologyTerms,
      blockedHosts: List.unmodifiable(json.texts('blocked_hosts')),
      sources: List.unmodifiable(sources),
    );
  }

  /// When the whole registry was last reviewed.
  final CalendarDate checkedOn;

  /// Words that show that an item is about cancer.
  final RegExp oncologyTerms;

  /// Press wires that are never used, even when a source links to one.
  final List<String> blockedHosts;

  /// The sources, in the order that they are read.
  final List<SourceConfig> sources;

  /// The source with this [id], or null.
  SourceConfig? operator [](String id) =>
      sources.firstWhereOrNull((source) => source.id == id);
}
