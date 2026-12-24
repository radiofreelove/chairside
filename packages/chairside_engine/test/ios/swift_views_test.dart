import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';

/// Apple's audit guesses that some words "may be clipped", and the measuring in
/// `MeasuredRoom.swift` answers it. That measuring seldom notices one missing
/// line. So this test keeps everything out of the views that could hide one.
void main() {
  final views = Directory(p.join(repositoryRoot(), 'ios/Chairside/Views'));

  /// The lines of [swift] in the file [name] that could cut words off.
  List<String> cuts(String name, String swift) {
    final lines = [for (final line in swift.split('\n')) line.trim()];
    bool cutsWords(String line, String? next) {
      if (line.startsWith('//')) return false;
      if (line.contains('.lineLimit(')) {
        // Such a label takes all the width that it needs, and a field grows.
        final isWhole = line == '.lineLimit(1)' && next == '.fixedSize()';
        return !isWhole && line != '.lineLimit(3...)';
      }
      // `ReadingOrderTests.swift` proves that the header holds all its words.
      if (line.contains('.clipped(')) return name != 'Masthead.swift';
      // `Words` takes the height that it needs. What a switch says to assistive
      // technology is never drawn.
      if (line.contains(RegExp(r'\bText\('))) {
        return name != 'Words.swift' && !line.startsWith('Toggle(');
      }
      return line.contains(
        RegExp(
          r'\.(truncationMode|minimumScaleFactor|allowsTightening|clipShape|mask)\(',
        ),
      );
    }

    return [
      for (final (index, line) in lines.indexed)
        if (cutsWords(line, lines.elementAtOrNull(index + 1)))
          '$name:${index + 1}: $line',
    ];
  }

  test('no view cuts words off', () {
    final files = views.listSync().whereType<File>().toList();
    expect(files.map((it) => p.basename(it.path)), contains('StoryView.swift'));
    expect([
      for (final file in files)
        ...cuts(p.basename(file.path), file.readAsStringSync()),
    ], isEmpty);
  });

  test('a text takes the height that its words need', () {
    expect(
      File(p.join(views.path, 'Words.swift')).readAsStringSync(),
      contains('.fixedSize(horizontal: false, vertical: true)'),
    );
  });

  test('every way to cut words off is noticed', () {
    for (final line in [
      '.lineLimit(1)',
      '.lineLimit(2)',
      '.truncationMode(.tail)',
      '.minimumScaleFactor(0.5)',
      '.allowsTightening(true)',
      '.clipShape(Capsule())',
      '.mask(shape)',
      '.clipped()',
      'Text(story.headline)',
    ]) {
      expect(cuts('StoryView.swift', 'words\n  $line'), hasLength(1));
    }
    expect(cuts('Dock.swift', '.lineLimit(1)\n  .fixedSize()'), isEmpty);
  });
}
