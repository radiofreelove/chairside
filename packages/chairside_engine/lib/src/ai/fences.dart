import 'package:chairside_core/chairside_core.dart';

export 'package:chairside_core/chairside_core.dart' show visibleText;

/// Puts [fields] between [tag]s for a model to read as data.
///
/// The text comes from the internet, so it could try to close the tag and
/// give orders. Escaping makes that impossible.
String fenced(String tag, Map<String, String> fields) => [
  '<$tag>',
  for (final MapEntry(key: name, value: text) in fields.entries)
    '<$name>${_escape(visibleText(text))}</$name>',
  '</$tag>',
].join('\n');

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');
