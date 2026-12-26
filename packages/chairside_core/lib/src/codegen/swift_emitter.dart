import '../crypto/edition_keyring.dart';
import '../crypto/edition_verifier.dart';
import '../crypto/encoding.dart';
import '../design/app_copy.dart';
import '../design/app_links.dart';
import '../design/color.dart';
import '../design/design_tokens.dart';
import '../enums/evidence_labels.dart';
import '../enums/wire_enums.dart';
import '../model/edition.dart';
import '../model/signed_edition_envelope.dart';
import '../model/wire_patterns.dart';
import '../reader/comparison.dart';
import '../reader/dates.dart';
import '../reader/edition_deck.dart';
import '../reader/model_names.dart';
import '../reader/reader_state.dart';
import '../reader/reader_state_machine.dart';
import '../reader/visit_prep.dart';
import '../rules/limits.dart';
import 'color_docs.dart';
import 'number_text.dart';
import 'swift_model_emitter.dart';

/// Writes `ChairsideContract.swift`, everything the iOS app shares with Dart.
///
/// The file holds data and strict types only. The app's behavior is written by
/// hand in Swift, and the shared test vectors hold the two together.
String emitSwiftContract(DesignTokens tokens, EditionKeyring keyring) {
  final swift = StringBuffer()
    ..writeln('// $generatedNotice')
    ..writeln(
      '// Sources: config/design_tokens.json, config/edition_keys.json, and',
    )
    ..writeln('// packages/chairside_core.')
    ..writeln()
    ..writeln('import Foundation')
    ..writeln();
  _writeLimits(swift);
  _writePatterns(swift);
  _writeVocabularies(swift);
  swift
    ..write(swiftDates(weekdays: weekdayNames, months: monthNames))
    ..writeln()
    ..write(swiftModels())
    ..writeln();
  _writeCertainty(swift);
  _writeTrustedKeys(swift, keyring);
  _writePalette(swift, tokens);
  _writeLayout(swift, tokens);
  _writeType(swift, tokens);
  _writeCopy(swift);
  _writeLinks(swift);
  return swift.toString();
}

void _writeLimits(StringBuffer swift) {
  swift
    ..writeln('/// The limits that both platforms share.')
    ..write('enum ChairsideLimits {');
  for (final (doc, name, value) in [
    ('The most stories in one edition.', 'maxStories', Edition.maxStories),
    (
      'The largest signed file that is looked at, in bytes.',
      'maxEnvelopeBytes',
      maxEnvelopeBytes,
    ),
    (
      'The largest decoded edition, in bytes.',
      'maxPayloadBytes',
      maxPayloadBytes,
    ),
    (
      'How far ahead of the clock an edition may be dated.',
      'maxClockSkewSeconds',
      maxClockSkew.inSeconds,
    ),
    (
      'The app asks for a new edition on resume only after this long.',
      'refetchAfterSeconds',
      refetchAfter.inSeconds,
    ),
    (
      'An edition older than this is shown with a calm notice.',
      'staleAfterSeconds',
      staleAfter.inSeconds,
    ),
    (
      'The most characters in a private question, as Unicode scalars.',
      'maxQuestionLength',
      maxQuestionLength,
    ),
    (
      'The most characters in the visit note, as Unicode scalars.',
      'maxVisitNoteLength',
      maxVisitNoteLength,
    ),
    ('The most quiet nods kept on a device.', 'maxNods', maxNods),
  ]) {
    swift
      ..writeln()
      ..writeln('  /// $doc')
      ..writeln('  static let $name = $value');
  }
  swift
    ..writeln('}')
    ..writeln();
}

void _writePatterns(StringBuffer swift) {
  swift
    ..writeln('/// Regular expressions, the same character for character.')
    ..write('enum ChairsidePattern {');
  for (final (doc, name, pattern) in [
    ('A lowercase UUID.', 'uuid', uuidPattern),
    ('A signing key id, such as `2027-01`.', 'keyID', keyIdPattern),
    ('A plain https link.', 'httpsURL', httpsUrlPattern),
    ('Standard base64 with padding.', 'base64', base64Pattern),
    (
      'A number that a story compares. Match it in any letter case.',
      'comparedQuantity',
      comparedQuantityPattern,
    ),
    (
      'The words between two compared numbers.',
      'comparisonConnector',
      comparisonConnectorPattern,
    ),
    ('The end of a sentence.', 'sentenceEnd', sentenceEndPattern),
  ]) {
    swift
      ..writeln()
      ..writeln('  /// $doc')
      ..writeln('  static let $name = ##"$pattern"##');
  }
  swift
    ..writeln()
    ..writeln('  /// Whether `pattern` matches the whole of `text`.')
    ..writeln('  ///')
    ..writeln(
      '  /// A `\$` also matches before a line break at the end, so the length '
      'is',
    )
    ..writeln('  /// compared as well.')
    ..writeln(
      '  static func matches(_ text: String, _ pattern: String) -> Bool {',
    )
    ..writeln('    text.range(of: pattern, options: .regularExpression)')
    ..writeln('      == text.startIndex..<text.endIndex')
    ..writeln('  }')
    ..writeln('}')
    ..writeln();
}

void _writeVocabularies(StringBuffer swift) {
  void vocabulary(
    String doc,
    String name,
    Iterable<(String, String)> cases, {
    String conformances = 'String, CaseIterable, Codable, Hashable, Sendable',
  }) {
    swift
      ..writeln('/// $doc')
      ..writeln('enum $name: $conformances {');
    for (final (caseName, wire) in cases) {
      swift.writeln('  case $caseName = "$wire"');
    }
    swift
      ..writeln('}')
      ..writeln();
  }

  vocabulary(
    'The cancer topics a story can carry, in their fixed display order.',
    'CancerTag',
    CancerTag.values.map((tag) => (tag.name, tag.wire)),
  );
  vocabulary(
    'The kind of evidence behind a story.',
    'EvidenceStage',
    EvidenceStage.values.map((stage) => (stage.name, stage.wire)),
  );
  vocabulary(
    'Where a decision or finding applies.',
    'Jurisdiction',
    Jurisdiction.values.map((place) => (place.name, place.wire)),
  );
  vocabulary(
    'The approval route a regulator stated.',
    'ApprovalPathway',
    ApprovalPathway.values.map((pathway) => (pathway.name, pathway.wire)),
  );
  vocabulary(
    'The light or dark look that the reader chose.',
    'ChairsideReaderLook',
    ReaderLook.values.map((look) => (look.name, look.wire)),
  );
  vocabulary(
    "The side of the screen where the reader's thumb rests.",
    'ChairsideThumbSide',
    ThumbSide.values.map((side) => (side.name, side.wire)),
  );
  vocabulary(
    "The reader's text size choice in the comfort sheet.",
    'ChairsideComfortSize',
    ComfortSize.values.map((size) => (size.name, size.wire)),
  );
  vocabulary(
    'Why an edition was refused.',
    'ChairsideEditionRejection',
    EditionRejection.values.map((reason) => (reason.name, reason.wire)),
    conformances: 'String, CaseIterable, Error, Hashable, Sendable',
  );
  vocabulary(
    'Where the reader removed a saved story from.',
    'ChairsideRemovalOrigin',
    RemovalOrigin.values.map((origin) => (origin.name, origin.wire)),
  );
}

void _writeCertainty(StringBuffer swift) {
  swift
    ..writeln('/// How settled a finding is, in words and in steps.')
    ..writeln('struct ChairsideCertainty: Hashable, Sendable {')
    ..writeln('  /// The number of steps in the full scale.')
    ..writeln('  static let maxSteps = ${EvidenceCertainty.maxSteps}')
    ..writeln()
    ..writeln('  /// How many steps are filled.')
    ..writeln('  let steps: Int')
    ..writeln()
    ..writeln('  /// The meaning of the step in plain words.')
    ..writeln('  let label: String')
    ..writeln()
    ..writeln('  /// How settled the evidence is for a stage and a pathway.')
    ..writeln(
      '  static func of(_ stage: EvidenceStage, _ pathway: ApprovalPathway) '
      '-> ChairsideCertainty {',
    )
    ..writeln('    switch (stage, pathway) {');
  for (final stage in EvidenceStage.values) {
    for (final pathway in ApprovalPathway.values) {
      final certainty = evidenceCertainty(stage, pathway: pathway);
      swift
        ..writeln('    case (.${stage.name}, .${pathway.name}):')
        ..writeln(
          '      ChairsideCertainty(steps: ${certainty.steps}, '
          'label: "${certainty.label}")',
        );
    }
  }
  swift
    ..writeln('    }')
    ..writeln('  }')
    ..writeln('}')
    ..writeln();
}

void _writeTrustedKeys(StringBuffer swift, EditionKeyring keyring) {
  swift
    ..writeln('/// The public keys that may sign an edition.')
    ..writeln('enum ChairsideTrustedKeys {')
    ..writeln('  /// The key that signs editions now.')
    ..writeln('  static let activeKeyID = "${keyring.activeKeyId}"')
    ..writeln()
    ..writeln('  /// The key that takes over next.')
    ..writeln('  static let nextKeyID = "${keyring.nextKeyId}"')
    ..writeln()
    ..writeln(
      '  /// Standard base64 by key id. Empty until the real keys are in',
    )
    ..writeln(
      '  /// `config/edition_keys.json`, so nothing can be trusted yet.',
    );
  if (keyring.trustedKeys.isEmpty) {
    swift.writeln('  static let publicKeys: [String: String] = [:]');
  } else {
    swift.writeln('  static let publicKeys: [String: String] = [');
    for (final MapEntry(key: id, value: key) in keyring.trustedKeys.entries) {
      swift.writeln('    "$id": "${encodeStandardBase64(key)}",');
    }
    swift.writeln('  ]');
  }
  swift
    ..writeln('}')
    ..writeln();
}

void _writePalette(StringBuffer swift, DesignTokens tokens) {
  swift
    ..writeln('/// The colors of one look, as 24-bit RGB values.')
    ..write('struct ChairsidePalette: Hashable, Sendable {');
  for (final role in PaletteColor.values) {
    swift
      ..writeln()
      ..writeln('  /// ${paletteColorDocs[role]}')
      ..writeln('  let ${role.name}: UInt32');
  }
  for (final palette in tokens.palettes.values) {
    swift
      ..writeln()
      ..writeln('  /// ${paletteDocs[palette.id]}')
      ..writeln('  static let ${palette.id.name} = ChairsidePalette(');
    for (final role in PaletteColor.values) {
      final comma = role == PaletteColor.values.last ? '' : ',';
      swift.writeln('    ${role.name}: ${_hex(palette[role])}$comma');
    }
    swift.writeln('  )');
  }
  swift
    ..writeln()
    ..writeln("  /// Chooses the look for the reader's settings.")
    ..writeln(
      '  static func of(dark: Bool, highContrast: Bool) -> ChairsidePalette {',
    )
    ..writeln('    switch (dark, highContrast) {');
  for (final highContrast in [false, true]) {
    for (final dark in [false, true]) {
      final id = PaletteId.of(dark: dark, highContrast: highContrast);
      swift.writeln('    case ($dark, $highContrast): ${id.name}');
    }
  }
  swift
    ..writeln('    }')
    ..writeln('  }')
    ..writeln('}')
    ..writeln();
}

void _writeLayout(StringBuffer swift, DesignTokens tokens) {
  void group(String doc, String name, Map<String, double> values) {
    swift
      ..writeln('  /// $doc')
      ..writeln('  enum $name {');
    for (final MapEntry(:key, :value) in values.entries) {
      swift.writeln('    static let $key: Double = ${numberText(value)}');
    }
    swift
      ..writeln('  }')
      ..writeln();
  }

  final scale = tokens.textScale;
  final motion = tokens.motion;
  swift
    ..writeln('/// Every size, distance, and duration.')
    ..writeln('enum ChairsideLayoutTokens {')
    ..writeln('  /// How text grows.')
    ..writeln('  enum TextScale {')
    ..writeln('    static let least: Double = ${numberText(scale.min)}')
    ..writeln('    static let most: Double = ${numberText(scale.max)}')
    ..writeln(
      '    static let stopGrowingAt: Double = '
      '${numberText(scale.stopGrowingAt)}',
    )
    ..writeln('    static let fitFloor: Double = ${numberText(scale.fitFloor)}')
    ..writeln(
      '    static let stackRowsAbove: Double = '
      '${numberText(scale.stackRowsAbove)}',
    )
    ..writeln(
      '    static let stackRowsBelowWidth: Double = '
      '${numberText(scale.stackRowsBelowWidth)}',
    )
    ..writeln(
      '    static let captionBesideNumber: Double = '
      '${numberText(scale.captionBesideNumber)}',
    )
    ..writeln()
    ..writeln(
      '    static func comfort(_ size: ChairsideComfortSize) -> Double {',
    )
    ..writeln('      switch size {');
  for (final size in ComfortSize.values) {
    swift.writeln(
      '      case .${size.name}: ${numberText(scale.comfort[size]!)}',
    );
  }
  swift
    ..writeln('      }')
    ..writeln('    }')
    ..writeln('  }')
    ..writeln();
  group('The spacing steps in points.', 'Space', tokens.space);
  group('The corner radii in points.', 'Radius', tokens.radius);
  group('The size of things that can be pressed.', 'Target', {
    'primaryHeight': tokens.target.primaryHeight,
    'dock': tokens.target.dock,
    'dockPrimary': tokens.target.dockPrimary,
    'compact': tokens.target.compact,
    'gap': tokens.target.gap,
  });
  group('The page geometry.', 'Page', {
    'minWidth': tokens.layout.minWidth,
    'minHeight': tokens.layout.minHeight,
    'compactBelow': tokens.layout.compactBelow,
    'readingWidth': tokens.layout.readingWidth,
    'mastheadMinHeight': tokens.layout.mastheadMinHeight,
    'sheetSpareRoom': tokens.layout.sheetSpareRoom,
    'gutter': tokens.layout.gutter,
    'gutterCompact': tokens.layout.gutterCompact,
  });
  group("The floating dock's shape.", 'Dock', {
    'height': tokens.dock.height,
    'margin': tokens.dock.margin,
    'padding': tokens.dock.padding,
    'radius': tokens.dock.radius,
    'opacity': tokens.dock.opacity,
    'blur': tokens.dock.blur,
    'toolLabelWidth': tokens.dock.toolLabelWidth,
    'oneRowFrom': tokens.dock.oneRowFrom,
    'stackAbove': tokens.dock.stackAbove,
  });
  group('The shape of small window panes.', 'Panes', {
    'slant': tokens.panes.slant,
    'gap': tokens.panes.gap,
    'width': tokens.panes.width,
    'height': tokens.panes.height,
    'stroke': tokens.panes.stroke,
  });
  group('How long things move, in seconds.', 'Motion', {
    for (final part in MotionToken.values) part.name: motion.durations[part]!,
    'reduced': motion.reduced,
  });
  swift
    ..writeln('  /// One corner of a pane, as fractions of its container.')
    ..writeln('  struct Corner: Hashable, Sendable {')
    ..writeln('    let x: Double')
    ..writeln('    let y: Double')
    ..writeln('  }');
  for (final (place, name, where) in [
    (WindowLightPlace.masthead, 'mastheadLight', 'the masthead'),
    (WindowLightPlace.endCard, 'endCardLight', 'the end card'),
  ]) {
    swift
      ..writeln()
      ..writeln('  /// The six panes of light behind $where.')
      ..writeln('  static let $name: [[Corner]] = [');
    for (final pane in tokens.windowLight[place]!) {
      swift.writeln('    [');
      for (final corner in pane) {
        swift.writeln(
          '      Corner(x: ${numberText(corner.x)}, '
          'y: ${numberText(corner.y)}),',
        );
      }
      swift.writeln('    ],');
    }
    swift.writeln('  ]');
  }
  swift
    ..writeln('}')
    ..writeln();
}

void _writeType(StringBuffer swift, DesignTokens tokens) {
  swift
    ..writeln('/// One text style at a text scale of 1.')
    ..writeln('struct ChairsideTypeStyle: Hashable, Sendable {')
    ..writeln('  /// The PostScript name of the bundled variable font.')
    ..writeln('  let fontName: String')
    ..writeln()
    ..writeln('  /// The size in points.')
    ..writeln('  let size: Double')
    ..writeln()
    ..writeln('  /// The line height as a multiple of the size.')
    ..writeln('  let lineHeight: Double')
    ..writeln()
    ..writeln('  /// The weight, from 400 to 700.')
    ..writeln('  let weight: Double')
    ..writeln()
    ..writeln('  /// The letter spacing as a multiple of the size.')
    ..writeln('  let tracking: Double')
    ..writeln('}')
    ..writeln()
    ..writeln('/// Every text style and the fonts they use.')
    ..writeln('enum ChairsideType {')
    ..writeln('  /// The PostScript names of the bundled fonts, by file name.')
    ..writeln('  static let fonts: [String: String] = [');
  for (final font in tokens.fonts.values) {
    swift.writeln(
      '    "${font.file.split('/').last}.ttf": "${font.postScriptName}",',
    );
  }
  swift.writeln('  ]');
  for (final style in tokens.type.values) {
    swift
      ..writeln()
      ..writeln('  /// The `${style.id}` style.')
      ..writeln('  static let ${camelCase(style.id)} = ChairsideTypeStyle(')
      ..writeln('    fontName: "${style.font.postScriptName}",')
      ..writeln('    size: ${numberText(style.size)},')
      ..writeln('    lineHeight: ${numberText(style.lineHeight)},')
      ..writeln('    weight: ${style.weight},')
      ..writeln('    tracking: ${numberText(style.tracking)}')
      ..writeln('  )');
  }
  swift
    ..writeln('}')
    ..writeln();
}

/// The blanks in [AppCopy] that hold a number.
const _numberBlanks = {
  'current',
  'total',
  'step',
  'steps',
  'count',
  'limit',
  'rules',
};

void _writeCopy(StringBuffer swift) {
  swift
    ..writeln('/// Every fixed string that a reader sees or hears.')
    ..writeln('enum ChairsideCopy {');
  for (final MapEntry(:key, value: words) in AppCopy.all.entries) {
    final blanks = copyBlanks(words);
    if (blanks.isEmpty) {
      swift.writeln('  static let $key = "${_escape(words)}"');
      continue;
    }
    final parameters = [
      for (final blank in blanks)
        '$blank: ${_numberBlanks.contains(blank) ? 'Int' : 'String'}',
    ].join(', ');
    final text = fillCopy(_escape(words), {
      for (final blank in blanks) blank: '\\($blank)',
    });
    swift
      ..writeln()
      ..writeln('  static func $key($parameters) -> String {')
      ..writeln('    "$text"')
      ..writeln('  }')
      ..writeln();
  }
  swift
    ..writeln('}')
    ..writeln();
}

void _writeLinks(StringBuffer swift) {
  swift
    ..writeln('/// Every web address that the app knows.')
    ..write('enum ChairsideLinks {');
  for (final (doc, name, value) in [
    ('The one file that the app downloads.', 'editionURL', AppLinks.editionUrl),
    ('How stories are made.', 'methodURL', AppLinks.methodUrl),
    (
      'Published corrections and retractions.',
      'correctionsURL',
      AppLinks.correctionsUrl,
    ),
    ('The privacy policy.', 'privacyURL', AppLinks.privacyUrl),
    ('Where readers report an error.', 'reportEmail', AppLinks.reportEmail),
  ]) {
    swift
      ..writeln()
      ..writeln('  /// $doc')
      ..writeln('  static let $name = "$value"');
  }
  swift
    ..writeln('}')
    ..writeln()
    ..writeln('/// What readers call each model, by its identifier.')
    ..writeln('let chairsideModelNames: [String: String] = [');
  for (final MapEntry(key: id, value: name) in modelNames.entries) {
    swift.writeln('  "$id": "$name",');
  }
  swift
    ..writeln(']')
    ..writeln()
    ..writeln('/// The style of the printed visit prep page.')
    ..writeln(
      'let chairsideVisitPrepPrintStyle = "${_escape(visitPrepPrintStyle)}"',
    );
}

String _escape(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll('"', r'\"')
    .replaceAll('\u00A0', r'\u{A0}');

String _hex(RgbColor color) => '0x${color.hex.substring(1)}';
