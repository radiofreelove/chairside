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

/// Returns [text] without characters that nobody can see.
///
/// Control codes, zero-width characters, and marks that change the reading
/// direction can hide words from a person and still reach a model.
String visibleText(String text) => text.replaceAll(_invisible, '');

final _invisible = RegExp(r'[^\P{C}\n\t]', unicode: true);
