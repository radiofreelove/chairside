final _subtitle = RegExp(r'\s*(?::| \(| = ).*$');
final _plos = RegExp('^PLoS|^PloS');
const _smallWords = {'a', 'an', 'and', 'for', 'in', 'of', 'on', 'the', 'to'};

/// The name of a journal the way it writes itself.
///
/// Indexes print `Journal of clinical oncology : official journal of ...` and
/// `Lancet (London, England)`. Readers know these journals by shorter names.
String journalName(String indexed) {
  final name = indexed
      .replaceFirst(_subtitle, '')
      .replaceFirst(_plos, 'PLOS')
      .replaceAll('. ', ' ')
      .trim();
  final words = [
    for (final (index, word) in name.split(' ').indexed)
      if (word.isNotEmpty)
        index > 0 && _smallWords.contains(word)
            ? word
            : word[0].toUpperCase() + word.substring(1),
  ];
  return switch (words.join(' ')) {
    'Lancet' => 'The Lancet',
    'BMJ' => 'The BMJ',
    'Neuro-oncology' => 'Neuro-Oncology',
    'PLOS One' => 'PLOS ONE',
    final spelled => spelled,
  };
}
