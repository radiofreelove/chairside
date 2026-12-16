/// The edition payload, format version 1.
///
/// See docs/edition-format.md. The JSON Schema in `schema/` and the golden
/// files in `test/goldens/` describe the same format; tests keep the three
/// in step.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'dates.dart';
import 'enums.dart';
import 'format_exception.dart';
import 'json_reader.dart';

/// The most stories one edition may hold.
const int maxStoriesPerEdition = 6;

/// Lowercase UUID, as the desk database writes it.
final uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// A DOI, written without a resolver prefix, for example `10.1056/abc123`.
final doiPattern = RegExp(r'^10\.\d{4,9}/\S+$');

/// A ClinicalTrials.gov number, for example `NCT00819208`.
final nctPattern = RegExp(r'^NCT\d{8}$');

/// A PubMed ID.
final pmidPattern = RegExp(r'^[1-9]\d{0,8}$');

/// The longest story credit, in characters (Unicode code points, as JSON
/// Schema counts them).
const int maxCreditLength = 400;

/// An absolute `https` URL with a host and no spaces.
final httpsUrlPattern = RegExp(r'^https://[^\s/?#]+(?:[/?#]\S*)?$');

/// One day's edition.
final class Edition {
  Edition({
    required this.editionDate,
    required DateTime publishedAt,
    required List<Story> stories,
    List<String> retractedIds = const [],
  }) : publishedAt = publishedAt.toUtc(),
       stories = List.unmodifiable(stories),
       retractedIds = List.unmodifiable(retractedIds) {
    final problem = _problem(this.stories, this.retractedIds);
    if (problem != null) throw ArgumentError(problem.message);
  }

  /// Reads a decoded edition JSON value.
  ///
  /// Throws [EditionFormatException] naming the first field that breaks the
  /// format. Unknown fields are ignored.
  factory Edition.fromJson(Object? json) {
    final reader = JsonObjectReader(json, r'$');
    reader.constant('format', format);
    reader.constant('version', version);
    final stories = reader.list(
      'stories',
      (value, path) => Story._fromJson(JsonObjectReader(value, path)),
      maxLength: maxStoriesPerEdition,
    );
    final retracted = reader.list('retracted_ids', (value, path) {
      if (value is! String || !uuidPattern.hasMatch(value)) {
        throw EditionFormatException(path, 'must be a lowercase UUID');
      }
      return value;
    });
    final problem = _problem(stories, retracted);
    if (problem != null) throw problem;
    return Edition(
      editionDate: reader.date('edition_date'),
      publishedAt: reader.timestamp('published_at'),
      stories: stories,
      retractedIds: retracted,
    );
  }

  /// Reads edition JSON from UTF-8 bytes, such as a verified payload.
  factory Edition.fromBytes(List<int> bytes) {
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw const EditionFormatException(r'$', 'must be UTF-8 text');
    }
    return Edition.fromJsonText(text);
  }

  /// Reads edition JSON text.
  factory Edition.fromJsonText(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw EditionFormatException(r'$', 'is not JSON: ${error.message}');
    }
    return Edition.fromJson(decoded);
  }

  /// The value of the `format` field.
  static const String format = 'chairside.edition';

  /// The value of the `version` field.
  static const int version = 1;

  final CalendarDate editionDate;

  /// When the edition was published, in UTC.
  final DateTime publishedAt;

  /// The stories, in reading order.
  final List<Story> stories;

  /// IDs of stories retracted in the last 90 days.
  final List<String> retractedIds;

  static EditionFormatException? _problem(
    List<Story> stories,
    List<String> retracted,
  ) {
    if (stories.length > maxStoriesPerEdition) {
      return EditionFormatException(
        r'$.stories',
        'must have at most $maxStoriesPerEdition items, '
            'found ${stories.length}',
      );
    }
    final seen = <String>{};
    for (var i = 0; i < stories.length; i++) {
      if (!seen.add(stories[i].id)) {
        return EditionFormatException(
          '\$.stories[$i].id',
          'repeats an earlier story ID',
        );
      }
    }
    final retractedSeen = <String>{};
    for (var i = 0; i < retracted.length; i++) {
      final id = retracted[i];
      if (!retractedSeen.add(id)) {
        return EditionFormatException(
          '\$.retracted_ids[$i]',
          'repeats an earlier ID',
        );
      }
      if (seen.contains(id)) {
        return EditionFormatException(
          '\$.retracted_ids[$i]',
          'names a story that is still in the edition',
        );
      }
    }
    return null;
  }

  /// The JSON value, with fields in a fixed order.
  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'edition_date': editionDate.toString(),
    'published_at': formatUtcTimestamp(publishedAt),
    'stories': [for (final story in stories) story.toJson()],
    'retracted_ids': retractedIds,
  };

  /// Compact UTF-8 JSON: the bytes that are signed and published.
  Uint8List toPayloadBytes() => utf8.encode(jsonEncode(toJson()));

  /// Indented JSON for people to read, ending with a newline.
  String toPrettyJson() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}

/// One story in an edition.
final class Story {
  Story({
    required this.id,
    required this.cancerTag,
    required this.evidenceStage,
    required this.jurisdiction,
    required this.approvalPathway,
    required this.isSupportiveCare,
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required List<GlossaryEntry> glossary,
    required this.primarySource,
    required this.correctionNote,
    required DateTime updatedAt,
  }) : glossary = List.unmodifiable(glossary),
       updatedAt = updatedAt.toUtc() {
    if (!uuidPattern.hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'must be a lowercase UUID');
    }
    for (final (name, value) in [
      ('badge', badge),
      ('headline', headline),
      ('whyItMatters', whyItMatters),
      ('layerTwoBody', layerTwoBody),
      ('studyContext', studyContext),
    ]) {
      if (value.trim().isEmpty) {
        throw ArgumentError.value(value, name, 'must not be empty');
      }
    }
    if (correctionNote != null && correctionNote!.trim().isEmpty) {
      throw ArgumentError.value(
        correctionNote,
        'correctionNote',
        'must be null or text',
      );
    }
  }

  /// Reads one story JSON value.
  factory Story.fromJson(Object? json) =>
      Story._fromJson(JsonObjectReader(json, r'$'));

  factory Story._fromJson(JsonObjectReader reader) {
    return Story(
      id: reader.matching('id', uuidPattern, 'a lowercase UUID'),
      cancerTag: reader.wire('cancer_tag', CancerTag.fromWire, 'cancer tag'),
      evidenceStage: reader.wire(
        'evidence_stage',
        EvidenceStage.fromWire,
        'evidence stage',
      ),
      jurisdiction: reader.wire(
        'jurisdiction',
        Jurisdiction.fromWire,
        'jurisdiction',
      ),
      approvalPathway: reader.wire(
        'approval_pathway',
        ApprovalPathway.fromWire,
        'approval pathway',
      ),
      isSupportiveCare: reader.boolean('is_supportive_care'),
      badge: reader.text('badge'),
      headline: reader.text('headline'),
      whyItMatters: reader.text('why_it_matters'),
      layerTwoBody: reader.text('layer_two_body'),
      studyContext: reader.text('study_context'),
      glossary: reader.list(
        'glossary',
        (value, path) => GlossaryEntry._fromJson(JsonObjectReader(value, path)),
      ),
      primarySource: PrimarySource._fromJson(reader.object('primary_source')),
      correctionNote: reader.nullableText('correction_note'),
      updatedAt: reader.timestamp('updated_at'),
    );
  }

  /// UUID, stable across corrections.
  final String id;
  final CancerTag cancerTag;
  final EvidenceStage evidenceStage;
  final Jurisdiction jurisdiction;
  final ApprovalPathway approvalPathway;
  final bool isSupportiveCare;
  final String badge;
  final String headline;

  /// Layer 1.
  final String whyItMatters;

  /// Layer 2, shown under Study notes.
  final String layerTwoBody;
  final String studyContext;
  final List<GlossaryEntry> glossary;
  final PrimarySource primarySource;

  /// Null, or the editor's published correction.
  final String? correctionNote;

  /// When the story last changed, in UTC.
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'cancer_tag': cancerTag.wire,
    'evidence_stage': evidenceStage.wire,
    'jurisdiction': jurisdiction.wire,
    'approval_pathway': approvalPathway.wire,
    'is_supportive_care': isSupportiveCare,
    'badge': badge,
    'headline': headline,
    'why_it_matters': whyItMatters,
    'layer_two_body': layerTwoBody,
    'study_context': studyContext,
    'glossary': [for (final entry in glossary) entry.toJson()],
    'primary_source': primarySource.toJson(),
    'correction_note': correctionNote,
    'updated_at': formatUtcTimestamp(updatedAt),
  };
}

/// A plain-language definition shown from a story's study notes.
final class GlossaryEntry {
  GlossaryEntry({required this.term, required this.definition}) {
    if (term.trim().isEmpty || definition.trim().isEmpty) {
      throw ArgumentError('A glossary entry needs a term and a definition');
    }
  }

  factory GlossaryEntry._fromJson(JsonObjectReader reader) => GlossaryEntry(
    term: reader.text('term'),
    definition: reader.text('definition'),
  );

  final String term;
  final String definition;

  Map<String, Object?> toJson() => {'term': term, 'definition': definition};
}

/// The source a story is based on.
final class PrimarySource {
  PrimarySource({
    required this.title,
    required this.publisher,
    required this.url,
    required this.publishedOn,
    this.identifiers = const StudyIdentifiers(),
    this.credit,
  }) {
    if (title.trim().isEmpty || publisher.trim().isEmpty) {
      throw ArgumentError('A primary source needs a title and a publisher');
    }
    if (credit case final text?
        when text.trim().isEmpty || text.runes.length > maxCreditLength) {
      throw ArgumentError.value(
        credit,
        'credit',
        'must be null or 1 to $maxCreditLength characters of text',
      );
    }
    if (!httpsUrlPattern.hasMatch(url)) {
      throw ArgumentError.value(url, 'url', 'must be an https URL');
    }
  }

  factory PrimarySource._fromJson(JsonObjectReader reader) => PrimarySource(
    title: reader.text('title'),
    publisher: reader.text('publisher'),
    url: reader.matching('url', httpsUrlPattern, 'an https URL'),
    publishedOn: reader.date('published_on'),
    identifiers: StudyIdentifiers._fromJson(reader.object('identifiers')),
    credit: reader.optionalText('credit', maxLength: maxCreditLength),
  );

  final String title;
  final String publisher;

  /// The source record's URL, exactly as fetched. Always `https`.
  final String url;
  final CalendarDate publishedOn;
  final StudyIdentifiers identifiers;

  /// The credit a source's terms ask for, shown under the source link, such
  /// as naming the agency, the licence, or when a trial record was read.
  /// Added within version 1; absent from JSON when there is none, so earlier
  /// editions and earlier apps are unaffected.
  final String? credit;

  Map<String, Object?> toJson() => {
    'title': title,
    'publisher': publisher,
    'url': url,
    'published_on': publishedOn.toString(),
    'identifiers': identifiers.toJson(),
    'credit': ?credit,
  };
}

/// Study identifiers. Each is optional and omitted from JSON when absent.
final class StudyIdentifiers {
  const StudyIdentifiers({this.doi, this.nct, this.pmid});

  factory StudyIdentifiers._fromJson(JsonObjectReader reader) =>
      StudyIdentifiers(
        doi: reader.optionalMatching('doi', doiPattern, 'a DOI (10.xxxx/...)'),
        nct: reader.optionalMatching('nct', nctPattern, 'an NCT number'),
        pmid: reader.optionalMatching('pmid', pmidPattern, 'a PubMed ID'),
      );

  final String? doi;
  final String? nct;
  final String? pmid;

  bool get isEmpty => doi == null && nct == null && pmid == null;

  Map<String, Object?> toJson() => {'doi': ?doi, 'nct': ?nct, 'pmid': ?pmid};
}
