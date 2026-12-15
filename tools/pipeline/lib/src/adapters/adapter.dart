/// What every source adapter shares.
library;

import 'package:chairside_model/chairside_model.dart';

import '../fetched_item.dart';
import '../net/safe_fetch.dart';
import '../sources/source_config.dart';

/// What an adapter needs to read a source.
final class AdapterContext {
  const AdapterContext({
    required this.fetcher,
    required this.contact,
    required this.today,
  });

  final SafeFetcher fetcher;
  final ContactSettings contact;

  /// Today's date in UTC, for date-bounded queries.
  final CalendarDate today;
}

/// Reads one kind of source.
abstract interface class SourceAdapter {
  /// Returns at most [SourceConfig.maxItems] items, newest first where the
  /// source gives dates. Items whose link cannot be made https are left out.
  Future<List<FetchedItem>> fetch(SourceConfig source, AdapterContext context);
}

/// Thrown when a source's response cannot be read.
final class AdapterException implements Exception {
  const AdapterException(this.sourceId, this.message);

  final String sourceId;
  final String message;

  @override
  String toString() => 'AdapterException($sourceId): $message';
}

/// Makes [link] an absolute https URL, or returns null.
///
/// Relative links resolve against [base]. A plain http link is upgraded to
/// https only when its host is the source's own host (with or without
/// `www.`), because those sites are known to serve https.
String? httpsLink(String link, Uri base) {
  final trimmed = link.trim();
  if (trimmed.isEmpty) return null;
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null) return null;
  var uri = base.resolveUri(parsed);
  if (uri.scheme == 'http' && !uri.hasPort && _sameSite(uri.host, base.host)) {
    uri = Uri(
      scheme: 'https',
      host: uri.host,
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
    );
  }
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443)) {
    return null;
  }
  return uri.removeFragment().toString();
}

bool _sameSite(String a, String b) {
  String bare(String host) =>
      host.toLowerCase().startsWith('www.') ? host.substring(4) : host;
  return bare(a) == bare(b.toLowerCase());
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// The calendar date written in a feed or API date, in the source's own
/// time zone. Understands ISO 8601 (`2026-12-15`, `2026-12-15T09:00:00Z`),
/// RFC 822 (`Tue, 15 Dec 2026 09:52:27 EST`) and US `12/10/2026`.
CalendarDate? parseSourceDate(String? text) {
  if (text == null) return null;
  final value = text.trim();
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (iso != null) {
    return CalendarDate.tryParse('${iso[1]}-${iso[2]}-${iso[3]}');
  }
  final rfc = RegExp(
    r'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})',
  ).firstMatch(value);
  if (rfc != null) {
    final month = _months[rfc[2]!.toLowerCase()];
    if (month == null) return null;
    return _date(int.parse(rfc[3]!), month, int.parse(rfc[1]!));
  }
  final us = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(value);
  if (us != null) {
    return _date(int.parse(us[3]!), int.parse(us[1]!), int.parse(us[2]!));
  }
  return null;
}

CalendarDate? _date(int year, int month, int day) {
  String two(int n) => n.toString().padLeft(2, '0');
  return CalendarDate.tryParse('$year-${two(month)}-${two(day)}');
}

/// Sorts newest first (undated last) and keeps at most [limit].
List<FetchedItem> newestFirst(List<FetchedItem> items, int limit) {
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final da = a.$2.publishedOn;
    final db = b.$2.publishedOn;
    if (da == null && db == null) return a.$1.compareTo(b.$1);
    if (da == null) return 1;
    if (db == null) return -1;
    final byDate = db.compareTo(da);
    return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
  });
  return [for (final (_, item) in indexed.take(limit)) item];
}
