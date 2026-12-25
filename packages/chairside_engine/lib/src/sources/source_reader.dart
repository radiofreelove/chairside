import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import 'clinical_trials.dart';
import 'europe_pmc.dart';
import 'fda_approvals.dart';
import 'govuk.dart';
import 'html_text.dart';
import 'identifiers.dart';
import 'pubmed.dart';
import 'rss.dart';
import 'source_visit.dart';

/// Lists and opens the items of a source.
abstract interface class SourceLibrary {
  /// The items that [source] lists, at most [SourceConfig.maxItems].
  ///
  /// Throws a [SourceFormatException] or a [PageFetchException] when the
  /// source cannot be read today.
  Future<List<ListedItem>> list(
    SourceConfig source, {
    required CalendarDate today,
  });

  /// The record of [item] with its full public text.
  ///
  /// Gives null when there is nothing to read: the page is gone, was withdrawn,
  /// moved to another site, or holds no text. Throws when the page may be back
  /// tomorrow.
  Future<SourceRecord?> open(SourceConfig source, ListedItem item);
}

/// Reads the public sources in `config/sources.json`.
final class SourceReader implements SourceLibrary {
  /// Creates a reader that gets its pages from [_pages].
  const SourceReader(this._pages);

  final PageFetcher _pages;

  @override
  Future<List<ListedItem>> list(
    SourceConfig source, {
    required CalendarDate today,
  }) async {
    final visit = SourceVisit(source, _pages);
    final items = await switch (source.adapter) {
      SourceAdapter.fdaApprovalsTable => listFdaApprovals(visit),
      SourceAdapter.rss => listFeed(visit),
      SourceAdapter.govukSearch => listGovukResults(visit),
      SourceAdapter.pubmed => listPubmedRecords(visit),
      SourceAdapter.europePmc => listEuropePmcRecords(visit, today: today),
      SourceAdapter.clinicalTrials => listTrialResults(visit, today: today),
    };
    return items.take(source.maxItems).toList();
  }

  @override
  Future<SourceRecord?> open(SourceConfig source, ListedItem item) async {
    final address = item.page;
    if (address == null) return item.record;
    final visit = SourceVisit(source, _pages);
    final page = await visit.fetch(address);
    if (page.statusCode == 404 || page.statusCode == 410) return null;
    if (!page.isFine) {
      visit.fail('answered with status ${page.statusCode}');
    }
    if (!visit.isOwn(page.url)) return null;
    return switch (source.adapter) {
      SourceAdapter.govukSearch => openGovukPage(visit, item.record, page),
      SourceAdapter.clinicalTrials => openTrialResults(
        visit,
        item.record,
        page,
      ),
      _ => _openArticle(visit, item.record, page),
    };
  }

  static SourceRecord? _openArticle(
    SourceVisit visit,
    SourceRecord record,
    FetchedPage page,
  ) {
    final type = page.headers['content-type'] ?? 'text/html';
    if (!type.contains('html')) return null;
    final body = page.text;
    final article = readArticle(body);
    if (article.text.isEmpty) return null;
    return record.withPage(
      text: shorten(article.text, visit.source.maxTextCharacters),
      identifiers: identifiersIn([article.text, ...article.links]),
    );
  }
}
