/// Wrapping untrusted text for a model.
library;

import 'candidate_record.dart';

/// Escapes the three characters that could open or close a tag.
String escapeXml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// Undoes [escapeXml], for text a model copied out of an envelope.
String unescapeXml(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

String _field(String name, String? value) =>
    value == null ? '' : '<$name>${escapeXml(value)}</$name>\n';

/// The candidate as labeled, escaped data blocks. Nothing inside can close
/// a block, because every `<` and `>` is escaped.
String candidateEnvelope(CandidateRecord record) {
  final buffer = StringBuffer()
    ..write('<untrusted_candidate_data>\n')
    ..write(_field('source_name', record.sourceName))
    ..write(_field('url', record.url))
    ..write(_field('published_on', record.publishedOn?.toString()))
    ..write(_field('publisher', record.publisher))
    ..write(_field('title', record.title))
    ..write(_field('public_text', record.modelText))
    ..write('</untrusted_candidate_data>');
  if (record.registryMetadata case final metadata?) {
    buffer
      ..write('\n<clinicaltrials_registry_metadata>\n')
      ..write(escapeXml(metadata))
      ..write('\n</clinicaltrials_registry_metadata>');
  }
  return buffer.toString();
}
