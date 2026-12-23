import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';

/// A source for a test. Its items come from the listing in [FakeSources].
Map<String, Object?> sourceJson(
  String id, {
  String host = 'one.example.org',
  bool isRegulator = false,
  bool requireOncologyTerms = false,
  bool enabled = true,
}) => {
  'id': id,
  'name': 'Source $id',
  'publisher': 'Example Journal of Oncology',
  'enabled': enabled,
  'authority': isRegulator ? 'us_fda' : 'peer_reviewed_journal',
  'license_tier': 'open_access',
  'adapter': 'rss',
  'endpoint': 'https://$host/$id.xml',
  'jurisdiction': isRegulator ? 'us' : 'international',
  'is_regulator': isRegulator,
  'max_items': 20,
  'window_days': null,
  'fetch_item_pages': true,
  'require_oncology_terms': requireOncologyTerms,
  'max_text_chars': 12000,
  'min_spacing_ms': 250,
  'credit': null,
  'terms_url': 'https://$host/terms',
  'terms_summary': 'Free to use.',
  'terms_checked_on': '2026-12-23',
};

/// A source registry with [configs].
SourceRegistry sourcesFrom(List<Map<String, Object?>> configs) =>
    SourceRegistry.parse(
      jsonEncode({
        'format': 'chairside.sources',
        'version': 1,
        'checked_on': '2026-12-23',
        'oncology_terms_pattern': r'\bcancers?\b',
        'blocked_hosts': ['prnewswire.com'],
        'sources': configs,
      }),
    );

/// Invented sources with the listings and pages that a test gives them.
final class FakeSources implements SourceLibrary {
  /// The items of each source, or the error that it answers with.
  final Map<String, Object> listings = {};

  /// The text of each page, an error, or null for a page that is gone.
  final Map<String, Object?> pages = {};

  /// Every visit, in order.
  final List<String> asked = [];

  /// The most sources that were ever read at the same time.
  int mostAtOnce = 0;

  int _listing = 0;

  @override
  Future<List<ListedItem>> list(
    SourceConfig source, {
    required CalendarDate today,
  }) async {
    asked.add('list ${source.id}');
    _listing++;
    if (_listing > mostAtOnce) mostAtOnce = _listing;
    await Future<void>.delayed(Duration.zero);
    _listing--;
    return switch (listings[source.id]) {
      final List<ListedItem> items => items,
      final Exception error => throw error,
      _ => const [],
    };
  }

  @override
  Future<SourceRecord?> open(SourceConfig source, ListedItem item) async {
    final url = item.record.url;
    asked.add('open $url');
    return switch (pages[url]) {
      final String text => item.record.withPage(text: text),
      final Exception error => throw error,
      _ => pages.containsKey(url) ? null : item.record,
    };
  }
}
