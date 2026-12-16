/// Steps 1 to 3 of the nightly run: fetch, screen, integrity.
library;

import 'package:chairside_model/chairside_model.dart';

import 'adapters/adapter.dart';
import 'adapters/adapters.dart';
import 'fetched_item.dart';
import 'integrity/integrity.dart';
import 'net/safe_fetch.dart';
import 'screen/screener.dart';
import 'sources/source_config.dart';

/// How one source's fetch went, for the desk's source health record.
final class SourceHealth {
  SourceHealth(this.sourceId);

  final String sourceId;
  int itemCount = 0;

  /// Null when the fetch succeeded.
  String? error;

  bool get ok => error == null;
}

/// The result of an intake run.
final class IntakeResult {
  const IntakeResult({required this.health, required this.report});

  final List<SourceHealth> health;
  final ScreenReport report;
}

/// Reads every enabled source, screens the items and checks integrity.
///
/// A source that fails is recorded and skipped; the run continues.
final class Intake {
  Intake({
    required this.sources,
    required this.fetcher,
    required this.today,
    SourceAdapter Function(AdapterKind)? adapters,
    IntegrityChecker? integrity,
  }) : _adapters = adapters ?? adapterFor,
       _integrity =
           integrity ??
           IntegrityChecker(
             crossref: CrossrefClient(fetcher, mailto: sources.contact.email),
             links: EuropePmcLinks(fetcher),
             trials: ClinicalTrialsLookup(fetcher),
           );

  final SourceList sources;
  final SafeFetcher fetcher;
  final CalendarDate today;
  final SourceAdapter Function(AdapterKind) _adapters;
  final IntegrityChecker _integrity;

  Future<IntakeResult> run({
    Set<String> knownUrlKeys = const {},
    Set<String> knownClusterKeys = const {},
    Set<String>? onlySources,
  }) async {
    final context = AdapterContext(
      fetcher: fetcher,
      contact: sources.contact,
      today: today,
    );
    final health = <SourceHealth>[];
    final items = <FetchedItem>[];
    for (final source in sources.enabled) {
      if (onlySources != null && !onlySources.contains(source.id)) continue;
      final record = SourceHealth(source.id);
      health.add(record);
      try {
        final fetched = await _adapters(source.adapter).fetch(source, context);
        record.itemCount = fetched.length;
        items.addAll(fetched);
      } on FetchException catch (error) {
        record.error = _short(error.toString());
      } on AdapterException catch (error) {
        record.error = _short(error.message);
      } on FormatException catch (error) {
        record.error = _short('Unreadable response: ${error.message}');
      }
    }
    final screener = Screener(fetcher: fetcher, today: today);
    final report = await screener.screen(
      items,
      knownUrlKeys: knownUrlKeys,
      knownClusterKeys: knownClusterKeys,
    );
    await _integrity.check(report.active);
    screener.recluster(report, knownClusterKeys);
    return IntakeResult(health: health, report: report);
  }

  static String _short(String text) =>
      text.length <= 300 ? text : '${text.substring(0, 297)}...';
}
