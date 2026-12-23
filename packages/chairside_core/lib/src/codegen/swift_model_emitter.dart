import '../model/edition.dart';
import '../model/signed_edition_envelope.dart';
import 'number_text.dart';

/// How one field is read and written.
enum _Kind {
  /// Always the same text.
  constantText,

  /// Always the same whole number.
  constantNumber,

  /// Text with at least one character.
  text,

  /// Text, or null.
  optionalText,

  /// A whole number from zero.
  count,

  /// True or false.
  flag,

  /// A list of texts.
  texts,

  /// Text that must match a shared pattern.
  pattern,

  /// A strict calendar date.
  date,

  /// A strict UTC timestamp.
  timestamp,

  /// A value from a fixed vocabulary.
  choice,

  /// Another model type, or a list of one.
  model,
}

final class _Field {
  const _Field(
    this.wire,
    this.kind,
    this.doc, {
    this.type = 'String',
    this.pattern,
    this.constant,
  });

  final String wire;
  final _Kind kind;
  final String doc;
  final String type;
  final String? pattern;
  final Object? constant;

  bool get isConstant =>
      kind == _Kind.constantText || kind == _Kind.constantNumber;

  /// The Swift name, with initialisms in capitals as Swift writes them.
  String get name => switch (wire) {
    'key_id' => 'keyID',
    'retracted_ids' => 'retractedIDs',
    'format' => 'format',
    _ => camelCase(wire),
  };
}

final class _Model {
  const _Model(
    this.name,
    this.doc,
    this.fields, {
    this.isIdentifiable = false,
    this.check = '',
  });

  final String name;
  final String doc;
  final List<_Field> fields;
  final bool isIdentifiable;

  /// Swift that runs at the end of `init(from:)`.
  final String check;
}

const _models = [
  _Model(
    'ChairsideEditionEnvelope',
    'The outer file. Holding one proves nothing until its signature is '
        'checked.',
    [
      _Field(
        'format',
        _Kind.constantText,
        '',
        constant: SignedEditionEnvelope.formatName,
      ),
      _Field(
        'version',
        _Kind.constantNumber,
        '',
        constant: SignedEditionEnvelope.formatVersion,
      ),
      _Field(
        'key_id',
        _Kind.pattern,
        'Which trusted key signed the payload.',
        pattern: 'keyID',
      ),
      _Field('payload', _Kind.text, 'The edition JSON in standard base64.'),
      _Field(
        'signature',
        _Kind.text,
        'The 64-byte Ed25519 signature in standard base64.',
      ),
    ],
  ),
  _Model(
    'ChairsideTakeaway',
    'One bold-lead bullet in the first layer of a story.',
    [
      _Field('label', _Kind.text, 'The bold lead, such as `The catch`.'),
      _Field('text', _Kind.text, 'One plain sentence.'),
    ],
  ),
  _Model('ChairsideGlossaryItem', 'A clinical word and its plain meaning.', [
    _Field('term', _Kind.text, 'The word as it appears in the story.'),
    _Field('definition', _Kind.text, 'What it means in everyday English.'),
  ]),
  _Model(
    'ChairsideSourceIdentifiers',
    'Public identifiers for a study. Any of them may be missing.',
    [
      _Field(
        'doi',
        _Kind.optionalText,
        'The Digital Object Identifier, without a URL prefix.',
        type: 'String?',
      ),
      _Field(
        'nct',
        _Kind.optionalText,
        'The ClinicalTrials.gov registration number.',
        type: 'String?',
      ),
      _Field(
        'pmid',
        _Kind.optionalText,
        'The PubMed record number.',
        type: 'String?',
      ),
    ],
  ),
  _Model(
    'ChairsidePrimarySource',
    'The public record a story was written from.',
    [
      _Field('title', _Kind.text, 'The title of the record, as published.'),
      _Field(
        'publisher',
        _Kind.text,
        'The journal or agency that published it.',
      ),
      _Field(
        'url',
        _Kind.pattern,
        'The exact https link from the source record.',
        pattern: 'httpsURL',
      ),
      _Field(
        'published_on',
        _Kind.date,
        'The day the record was published.',
        type: 'ChairsideDate',
      ),
      _Field(
        'credit',
        _Kind.optionalText,
        'The credit line the license asks for, or nil.',
        type: 'String?',
      ),
      _Field(
        'identifiers',
        _Kind.model,
        'Public identifiers for the study.',
        type: 'ChairsideSourceIdentifiers',
      ),
    ],
  ),
  _Model(
    'ChairsideAuditStamp',
    'The record of how a story was checked before it was published.',
    [
      _Field(
        'rules_passed',
        _Kind.count,
        'How many deterministic rules the story passed.',
        type: 'Int',
      ),
      _Field(
        'composite_score',
        _Kind.count,
        'The final score, out of 100.',
        type: 'Int',
      ),
      _Field(
        'verified_claims',
        _Kind.count,
        'How many claims were matched to a word-for-word source quote.',
        type: 'Int',
      ),
      _Field('drafter_model', _Kind.text, 'The model that wrote the draft.'),
      _Field(
        'auditor_models',
        _Kind.texts,
        'The independent models that checked it.',
        type: '[String]',
      ),
    ],
  ),
  _Model('ChairsideStory', 'One plain-language cancer research story.', [
    _Field(
      'id',
      _Kind.pattern,
      'A lowercase UUID that never changes, even after a correction.',
      pattern: 'uuid',
    ),
    _Field(
      'cancer_tag',
      _Kind.choice,
      'The topic readers can filter by.',
      type: 'CancerTag',
    ),
    _Field(
      'evidence_stage',
      _Kind.choice,
      'The kind of evidence.',
      type: 'EvidenceStage',
    ),
    _Field(
      'jurisdiction',
      _Kind.choice,
      'Where the finding or decision applies.',
      type: 'Jurisdiction',
    ),
    _Field(
      'approval_pathway',
      _Kind.choice,
      'The approval route, when a regulator stated one.',
      type: 'ApprovalPathway',
    ),
    _Field(
      'is_supportive_care',
      _Kind.flag,
      'Whether the main finding is about comfort or daily life.',
      type: 'Bool',
    ),
    _Field(
      'badge',
      _Kind.text,
      'The evidence label and topic at the top of the card.',
    ),
    _Field('headline', _Kind.text, 'One sentence that states the finding.'),
    _Field('why_it_matters', _Kind.text, 'The first-layer paragraph.'),
    _Field(
      'key_takeaways',
      _Kind.model,
      'Two or three bold-lead bullets.',
      type: '[ChairsideTakeaway]',
    ),
    _Field('how_it_works', _Kind.text, 'The second-layer explanation.'),
    _Field(
      'whats_missing',
      _Kind.text,
      'Study size, side effects, and what is not yet known.',
    ),
    _Field(
      'glossary',
      _Kind.model,
      'Plain meanings for the clinical words in the story.',
      type: '[ChairsideGlossaryItem]',
    ),
    _Field(
      'primary_source',
      _Kind.model,
      'The public record the story was written from.',
      type: 'ChairsidePrimarySource',
    ),
    _Field(
      'audit',
      _Kind.model,
      'How the story was checked.',
      type: 'ChairsideAuditStamp',
    ),
    _Field(
      'correction_note',
      _Kind.optionalText,
      'A correction shown with the story, or nil.',
      type: 'String?',
    ),
    _Field(
      'updated_at',
      _Kind.timestamp,
      'When the story last changed.',
      type: 'ChairsideTimestamp',
    ),
  ], isIdentifiable: true),
  _Model(
    'ChairsideEdition',
    "One day's edition: a short list of stories and the ids that were "
        'retracted.',
    [
      _Field('format', _Kind.constantText, '', constant: Edition.formatName),
      _Field(
        'version',
        _Kind.constantNumber,
        '',
        constant: Edition.formatVersion,
      ),
      _Field(
        'edition_date',
        _Kind.date,
        'The day the edition is for.',
        type: 'ChairsideDate',
      ),
      _Field(
        'published_at',
        _Kind.timestamp,
        'When this signed copy was made.',
        type: 'ChairsideTimestamp',
      ),
      _Field(
        'stories',
        _Kind.model,
        'The stories, in reading order.',
        type: '[ChairsideStory]',
      ),
      _Field(
        'retracted_ids',
        _Kind.texts,
        'Every story id that was published and later retracted.',
        type: '[String]',
      ),
    ],
    check: '''

    // No id may appear twice, or as both a live and a retracted story.
    var seen = Set<String>()
    for story in stories {
      guard seen.insert(story.id).inserted else {
        throw fields.broken(.stories, "repeats a story id")
      }
    }
    for id in retractedIDs {
      guard ChairsidePattern.matches(id, ChairsidePattern.uuid) else {
        throw fields.broken(.retractedIDs, "holds an id that is not a UUID")
      }
      guard seen.insert(id).inserted else {
        throw fields.broken(.retractedIDs, "repeats a story id")
      }
    }
''',
  ),
];

/// The Swift model types and the strict reader they share.
String swiftModels() => '$_strictReader\n${_models.map(_emit).join('\n')}';

String _emit(_Model model) {
  final fields = model.fields.where((field) => !field.isConstant);
  final conformances = [
    'Codable',
    'Hashable',
    if (model.isIdentifiable) 'Identifiable',
    'Sendable',
  ].join(', ');
  final swift = StringBuffer()
    ..writeln(_doc(model.doc, ''))
    ..write('struct ${model.name}: $conformances {');
  for (final field in fields) {
    swift
      ..writeln()
      ..writeln(_doc(field.doc, '  '))
      ..writeln('  let ${field.name}: ${field.type}');
  }
  swift
    ..writeln()
    ..writeln('  enum CodingKeys: String, CodingKey {');
  for (final field in model.fields) {
    swift.writeln(
      field.name == field.wire
          ? '    case ${field.name}'
          : '    case ${field.name} = "${field.wire}"',
    );
  }
  swift
    ..writeln('  }')
    ..writeln()
    ..writeln('  init(from decoder: any Decoder) throws {')
    ..writeln(
      '    let fields = try decoder.container(keyedBy: CodingKeys.self)',
    );
  for (final field in model.fields) {
    swift.writeln('    ${_read(field)}');
  }
  swift
    ..write(model.check)
    ..writeln('  }')
    ..writeln()
    ..writeln('  func encode(to encoder: any Encoder) throws {')
    ..writeln('    var fields = encoder.container(keyedBy: CodingKeys.self)');
  for (final field in model.fields) {
    swift.writeln(
      '    try fields.encode(${_written(field)}, forKey: .${field.name})',
    );
  }
  swift
    ..writeln('  }')
    ..writeln('}');
  return swift.toString();
}

String _read(_Field field) {
  final key = '.${field.name}';
  final value = switch (field.kind) {
    _Kind.constantText => 'try fields.constant($key, "${field.constant}")',
    _Kind.constantNumber => 'try fields.constant($key, ${field.constant})',
    _Kind.text => 'try fields.text($key)',
    _Kind.optionalText => 'try fields.optionalText($key)',
    _Kind.count => 'try fields.count($key)',
    _Kind.texts => 'try fields.texts($key)',
    _Kind.pattern =>
      'try fields.text($key, matching: ChairsidePattern.${field.pattern})',
    _Kind.date => 'try fields.date($key)',
    _Kind.timestamp => 'try fields.timestamp($key)',
    _Kind.choice ||
    _Kind.flag ||
    _Kind.model => 'try fields.decode(${field.type}.self, forKey: $key)',
  };
  return field.isConstant ? value : '${field.name} = $value';
}

String _written(_Field field) => switch (field.kind) {
  _Kind.constantText => '"${field.constant}"',
  _Kind.constantNumber => '${field.constant}',
  _Kind.date || _Kind.timestamp => '${field.name}.text',
  _ => field.name,
};

/// A doc comment, wrapped at 80 columns.
String _doc(String text, String indent) {
  final lines = <String>[];
  var line = '$indent///';
  for (final word in text.split(' ')) {
    if (line.length + 1 + word.length > 80) {
      lines.add(line);
      line = '$indent///';
    }
    line = '$line $word';
  }
  return [...lines, line].join('\n');
}

const _strictReader = r'''
extension KeyedDecodingContainer {
  /// An error about the field named `key`.
  func broken(_ key: Key, _ problem: String) -> DecodingError {
    DecodingError.dataCorruptedError(
      forKey: key, in: self, debugDescription: "\(key.stringValue) \(problem)")
  }

  /// Text with at least one character.
  func text(_ key: Key) throws -> String {
    let value = try decode(String.self, forKey: key)
    guard !value.isEmpty else { throw broken(key, "is empty") }
    return value
  }

  /// Text that matches the whole of `pattern`.
  func text(_ key: Key, matching pattern: String) throws -> String {
    let value = try text(key)
    guard ChairsidePattern.matches(value, pattern) else {
      throw broken(key, "has the wrong form")
    }
    return value
  }

  /// Text that may be null or missing, but never empty.
  func optionalText(_ key: Key) throws -> String? {
    guard let value = try decodeIfPresent(String.self, forKey: key) else {
      return nil
    }
    guard !value.isEmpty else { throw broken(key, "is empty") }
    return value
  }

  /// A list of texts, each with at least one character.
  func texts(_ key: Key) throws -> [String] {
    let values = try decode([String].self, forKey: key)
    guard !values.contains("") else { throw broken(key, "has an empty item") }
    return values
  }

  /// A whole number that is zero or more.
  func count(_ key: Key) throws -> Int {
    let value = try decode(Int.self, forKey: key)
    guard value >= 0 else { throw broken(key, "is negative") }
    return value
  }

  /// Text that must equal `expected`.
  func constant(_ key: Key, _ expected: String) throws {
    guard try decode(String.self, forKey: key) == expected else {
      throw broken(key, "is not \(expected)")
    }
  }

  /// A whole number that must equal `expected`.
  func constant(_ key: Key, _ expected: Int) throws {
    guard try decode(Int.self, forKey: key) == expected else {
      throw broken(key, "is not \(expected)")
    }
  }

  /// A strict calendar date.
  func date(_ key: Key) throws -> ChairsideDate {
    let value = try text(key)
    guard let date = ChairsideDate(value) else {
      throw broken(key, "is not a YYYY-MM-DD date")
    }
    return date
  }

  /// A strict UTC timestamp.
  func timestamp(_ key: Key) throws -> ChairsideTimestamp {
    let value = try text(key)
    guard let timestamp = ChairsideTimestamp(value) else {
      throw broken(key, "is not a YYYY-MM-DDTHH:MM:SSZ timestamp")
    }
    return timestamp
  }
}
''';

/// The strict date types, with the names of the days and months.
String swiftDates({
  required List<String> weekdays,
  required List<String> months,
}) {
  String names(List<String> values) =>
      [for (final value in values) '    "$value",\n'].join();
  return '''
/// A calendar day with no time and no time zone, written `YYYY-MM-DD`.
struct ChairsideDate: Comparable, Hashable, Sendable {
  /// The four-digit year.
  let year: Int

  /// The month, from 1 to 12.
  let month: Int

  /// The day of the month, from 1.
  let day: Int

  /// Reads a strict `YYYY-MM-DD` date, or gives nil.
  init?(_ text: String) {
    let bytes = Array(text.utf8)
    guard bytes.count == 10, bytes[4] == 0x2D, bytes[7] == 0x2D,
      let year = Self.number(bytes[0..<4]),
      let month = Self.number(bytes[5..<7]),
      let day = Self.number(bytes[8..<10]),
      month >= 1, month <= 12,
      day >= 1, day <= Self.days(inMonth: month, of: year)
    else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  /// The date that is `dayNumber` days after 1 January 1970.
  init(dayNumber: Int) {
    let shifted = dayNumber + 719_468
    let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
    let dayOfEra = shifted - era * 146_097
    let yearOfEra =
      (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096)
      / 365
    let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
    let shiftedMonth = (5 * dayOfYear + 2) / 153
    day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
    month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
    year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
  }

  /// The number of days after 1 January 1970.
  var dayNumber: Int {
    let shiftedYear = month <= 2 ? year - 1 : year
    let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
    let yearOfEra = shiftedYear - era * 400
    let dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
    let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
    return era * 146_097 + dayOfEra - 719_468
  }

  /// The weekday, from 1 for Monday to 7 for Sunday.
  var weekday: Int { ((dayNumber + 3) % 7 + 7) % 7 + 1 }

  /// The strict `YYYY-MM-DD` form.
  var text: String {
    "\\(Self.padded(year, 4))-\\(Self.padded(month, 2))-\\(Self.padded(day, 2))"
  }

  /// The date of an edition, such as `Wednesday, 23 December`.
  var editionText: String {
    "\\(Self.weekdays[weekday - 1]), \\(day) \\(Self.months[month - 1])"
  }

  /// A full date, such as `23 December 2026`.
  var longText: String { "\\(day) \\(Self.months[month - 1]) \\(year)" }

  static func < (left: ChairsideDate, right: ChairsideDate) -> Bool {
    (left.year, left.month, left.day) < (right.year, right.month, right.day)
  }

  /// Reads ASCII digits, or gives nil.
  static func number(_ digits: ArraySlice<UInt8>) -> Int? {
    var result = 0
    for digit in digits {
      guard digit >= 0x30, digit <= 0x39 else { return nil }
      result = result * 10 + Int(digit - 0x30)
    }
    return result
  }

  /// Writes `number` with zeros in front, up to `width` digits.
  static func padded(_ number: Int, _ width: Int) -> String {
    let digits = String(number)
    return String(repeating: "0", count: max(0, width - digits.count)) + digits
  }

  private static func days(inMonth month: Int, of year: Int) -> Int {
    switch month {
    case 2: (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  private static let weekdays = [
${names(weekdays)}  ]

  private static let months = [
${names(months)}  ]
}

/// A whole-second UTC moment, written `YYYY-MM-DDTHH:MM:SSZ`.
struct ChairsideTimestamp: Comparable, Hashable, Sendable {
  /// The UTC day.
  let date: ChairsideDate

  /// The seconds since the start of the UTC day.
  let secondOfDay: Int

  /// Reads a strict timestamp, or gives nil.
  init?(_ text: String) {
    let bytes = Array(text.utf8)
    guard bytes.count == 20, bytes[10] == 0x54, bytes[13] == 0x3A,
      bytes[16] == 0x3A, bytes[19] == 0x5A,
      let date = ChairsideDate(String(decoding: bytes[0..<10], as: UTF8.self)),
      let hour = ChairsideDate.number(bytes[11..<13]),
      let minute = ChairsideDate.number(bytes[14..<16]),
      let second = ChairsideDate.number(bytes[17..<19]),
      hour <= 23, minute <= 59, second <= 59
    else { return nil }
    self.date = date
    secondOfDay = hour * 3_600 + minute * 60 + second
  }

  /// The seconds since the start of 1970, in UTC.
  var secondsSince1970: Int { date.dayNumber * 86_400 + secondOfDay }

  /// The strict `YYYY-MM-DDTHH:MM:SSZ` form.
  var text: String {
    let hour = ChairsideDate.padded(secondOfDay / 3_600, 2)
    let minute = ChairsideDate.padded(secondOfDay / 60 % 60, 2)
    let second = ChairsideDate.padded(secondOfDay % 60, 2)
    return "\\(date.text)T\\(hour):\\(minute):\\(second)Z"
  }

  static func < (left: ChairsideTimestamp, right: ChairsideTimestamp) -> Bool {
    left.secondsSince1970 < right.secondsSince1970
  }
}
''';
}
