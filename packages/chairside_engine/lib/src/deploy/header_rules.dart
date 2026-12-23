import 'package:meta/meta.dart';

/// The rules of a Cloudflare `_headers` file.
///
/// Cloudflare skips a line that it does not understand and still serves the
/// page. [HeaderRules.parse] refuses such a line, so that a typing mistake
/// cannot quietly remove a security header.
@immutable
final class HeaderRules {
  const HeaderRules._(this._rules);

  /// Reads the text of a `_headers` file.
  ///
  /// Throws a [FormatException] for a line that Cloudflare would skip.
  factory HeaderRules.parse(String text) {
    final rules = <_Rule>[];
    for (final (index, rawLine) in text.split('\n').indexed) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      Never refuse(String problem) =>
          throw FormatException('Line ${index + 1} of the headers $problem');

      if (line.length > _maxLineLength) refuse('is too long.');
      if (line.startsWith('/') || line.contains('://')) {
        if (!line.startsWith('/') && !line.startsWith('https://')) {
          refuse('names an address that is not https.');
        }
        if ('*'.allMatches(line).length > 1) refuse('has two wildcards.');
        if (line.contains(' ')) refuse('has a space in its path.');
        if (rules.lastOrNull?.headers.isEmpty ?? false) {
          refuse('starts a rule, but the rule before it has no headers.');
        }
        rules.add(_Rule(line));
        continue;
      }
      if (rules.isEmpty) refuse('comes before any path.');
      final colon = line.indexOf(':');
      if (colon < 1) refuse('is not "Name: value".');
      final name = line.substring(0, colon).trim().toLowerCase();
      final value = line.substring(colon + 1).trim();
      if (!_headerName.hasMatch(name)) refuse('has a broken header name.');
      if (value.isEmpty) refuse('has no value.');
      rules.last.headers.add((name, value));
    }
    if (rules.isEmpty || rules.last.headers.isEmpty) {
      throw const FormatException('The headers end without a complete rule.');
    }
    return HeaderRules._(rules);
  }

  static const _maxLineLength = 2000;
  static final _headerName = RegExp(r'^[a-z0-9-]+$');

  final List<_Rule> _rules;

  /// The headers for [url] by lowercase name.
  ///
  /// When two rules set the same header, Cloudflare sends both values.
  Map<String, String> headersFor(Uri url) {
    final result = <String, String>{};
    for (final rule in _rules) {
      if (!rule.matches(url)) continue;
      for (final (name, value) in rule.headers) {
        result.update(name, (old) => '$old, $value', ifAbsent: () => value);
      }
    }
    return result;
  }
}

final class _Rule {
  _Rule(String pattern)
    : _hasHost = pattern.startsWith('https://'),
      _pattern = RegExp(
        '^${pattern.split('*').map(RegExp.escape).join('.*')}\$',
      );

  final bool _hasHost;
  final RegExp _pattern;
  final List<(String, String)> headers = [];

  bool matches(Uri url) =>
      _pattern.hasMatch(_hasHost ? 'https://${url.host}${url.path}' : url.path);
}
