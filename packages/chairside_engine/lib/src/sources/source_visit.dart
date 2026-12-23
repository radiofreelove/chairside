import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import '../http/safe_http.dart';

/// An item that a source lists.
@immutable
final class ListedItem {
  /// Creates an item.
  const ListedItem({required this.record, this.page});

  /// What the listing says about it.
  final SourceRecord record;

  /// Where its full public text is, or null when the listing holds all that
  /// the source's terms allow.
  final Uri? page;
}

/// A source answered, but not with something that can be used.
final class SourceFormatException implements Exception {
  /// Creates an exception with a [message] that is safe to print.
  const SourceFormatException(this.message);

  /// What happened. It names the source and never quotes the answer.
  final String message;

  @override
  String toString() => message;
}

/// One source, with the means to read it.
@immutable
final class SourceVisit {
  /// Creates a visit to [source].
  const SourceVisit(this.source, this._pages);

  /// The source.
  final SourceConfig source;

  final PageFetcher _pages;

  /// Reads [url] and accepts any status.
  Future<FetchedPage> fetch(Uri url) =>
      _pages.fetch(url, spacing: source.minSpacing);

  /// Reads [url] and expects a good answer.
  Future<FetchedPage> get(Uri url) async {
    final page = await fetch(url);
    if (!page.isFine) fail('answered with status ${page.statusCode}');
    return page;
  }

  /// Reads [url] and expects a JSON object.
  Future<Map<String, Object?>> getJson(Uri url) async => jsonOf(await get(url));

  /// The JSON object on [page].
  Map<String, Object?> jsonOf(FetchedPage page) {
    try {
      final value = jsonDecode(page.text);
      if (value is Map<String, Object?>) return value;
    } on FormatException {
      // Reported below with every other surprise.
    }
    failShape();
  }

  /// The address behind [link], or null when it leaves the source's own site.
  ///
  /// The terms in the registry cover the source's own pages and no others.
  Uri? ownPage(String link) {
    if (link.trim().isEmpty) return null;
    final Uri url;
    try {
      url = source.endpoint.resolve(link.trim()).removeFragment();
    } on FormatException {
      return null;
    }
    final secure = url.isScheme('http') ? url.replace(scheme: 'https') : url;
    return isOwn(secure) && isPlainHttpsUrl('$secure') ? secure : null;
  }

  /// Whether [url] is on the source's own site.
  bool isOwn(Uri url) => url.host == source.endpoint.host;

  /// A record with everything that is the same for the whole source.
  SourceRecord record({
    required String title,
    required String text,
    required String url,
    required CalendarDate publishedOn,
    SourceIdentifiers identifiers = const SourceIdentifiers(),
    String? publisher,
    List<String> publicationTypes = const [],
    TrialRegistryRecord? registry,
  }) => SourceRecord(
    sourceId: source.id,
    authority: source.authority,
    title: title,
    text: text,
    url: url,
    publishedOn: publishedOn,
    identifiers: identifiers,
    publisher: source.publisher ?? publisher ?? '',
    licenseTier: source.licenseTier,
    publicationTypes: publicationTypes,
    regulator: source.regulator,
    registry: registry,
  );

  /// Stops because the source has a [problem].
  Never fail(String problem) =>
      throw SourceFormatException('${source.id} $problem.');

  /// Stops because the answer does not look the way it did before.
  Never failShape() => fail('sent an answer in an unknown shape');
}
