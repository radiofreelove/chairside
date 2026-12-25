import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../enums/wire_enums.dart';
import 'calendar_date.dart';
import 'json_object.dart';
import 'wire_patterns.dart';

const _stringListEquals = ListEquality<String>();
const _takeawayListEquals = ListEquality<Takeaway>();
const _glossaryListEquals = ListEquality<GlossaryItem>();

int _utcEpochSecond(DateTime instant) {
  final us = instant.microsecondsSinceEpoch;
  return (us - (us % Duration.microsecondsPerSecond)) ~/
      Duration.microsecondsPerSecond;
}

/// One bold-lead bullet in the first layer of a story.
@immutable
final class Takeaway {
  /// Creates a takeaway.
  const Takeaway({required this.label, required this.text});

  /// Reads a takeaway from its wire form.
  factory Takeaway.fromJson(JsonObject json) =>
      Takeaway(label: json.text('label'), text: json.text('text'));

  /// The bold lead, such as `The catch`.
  final String label;

  /// One plain sentence.
  final String text;

  /// The wire form.
  Map<String, Object?> toJson() => {'label': label, 'text': text};

  @override
  bool operator ==(Object other) =>
      other is Takeaway && other.label == label && other.text == text;

  @override
  int get hashCode => Object.hash(label, text);
}

/// A clinical word and its plain meaning.
@immutable
final class GlossaryItem {
  /// Creates a glossary item.
  const GlossaryItem({required this.term, required this.definition});

  /// Reads a glossary item from its wire form.
  factory GlossaryItem.fromJson(JsonObject json) => GlossaryItem(
    term: json.text('term'),
    definition: json.text('definition'),
  );

  /// The word as it appears in the story.
  final String term;

  /// What it means in everyday English.
  final String definition;

  /// The wire form.
  Map<String, Object?> toJson() => {'term': term, 'definition': definition};

  @override
  bool operator ==(Object other) =>
      other is GlossaryItem &&
      other.term == term &&
      other.definition == definition;

  @override
  int get hashCode => Object.hash(term, definition);
}

/// Public identifiers for a study. Any of them may be missing.
@immutable
final class SourceIdentifiers {
  /// Creates a set of identifiers.
  const SourceIdentifiers({this.doi, this.nct, this.pmid});

  /// Reads identifiers from their wire form.
  factory SourceIdentifiers.fromJson(JsonObject json) => SourceIdentifiers(
    doi: json.optionalText('doi'),
    nct: json.optionalText('nct'),
    pmid: json.optionalText('pmid'),
  );

  /// The Digital Object Identifier, without a URL prefix.
  final String? doi;

  /// The ClinicalTrials.gov registration number.
  final String? nct;

  /// The PubMed record number.
  final String? pmid;

  /// The wire form.
  Map<String, Object?> toJson() => {'doi': doi, 'nct': nct, 'pmid': pmid};

  @override
  bool operator ==(Object other) =>
      other is SourceIdentifiers &&
      other.doi == doi &&
      other.nct == nct &&
      other.pmid == pmid;

  @override
  int get hashCode => Object.hash(doi, nct, pmid);
}

/// The public record a story was written from.
@immutable
final class PrimarySource {
  /// Creates a primary source.
  const PrimarySource({
    required this.title,
    required this.publisher,
    required this.url,
    required this.publishedOn,
    required this.credit,
    required this.identifiers,
  });

  /// Reads a primary source from its wire form.
  factory PrimarySource.fromJson(JsonObject json) {
    final url = json.text('url');
    if (!isPlainHttpsUrl(url)) json.fail('url', 'not a plain https link');
    return PrimarySource(
      title: json.text('title'),
      publisher: json.text('publisher'),
      url: url,
      publishedOn: json.date('published_on'),
      credit: json.optionalText('credit'),
      identifiers: SourceIdentifiers.fromJson(json.object('identifiers')),
    );
  }

  /// The title of the record, as published.
  final String title;

  /// The journal or agency that published it.
  final String publisher;

  /// The exact https link from the source record.
  final String url;

  /// The day the record was published.
  final CalendarDate publishedOn;

  /// The credit line the license asks for, or null when none is needed.
  final String? credit;

  /// Public identifiers for the study.
  final SourceIdentifiers identifiers;

  /// The wire form.
  Map<String, Object?> toJson() => {
    'title': title,
    'publisher': publisher,
    'url': url,
    'published_on': publishedOn.toString(),
    'credit': credit,
    'identifiers': identifiers.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrimarySource &&
          other.title == title &&
          other.publisher == publisher &&
          other.url == url &&
          other.publishedOn == publishedOn &&
          other.credit == credit &&
          other.identifiers == identifiers;

  @override
  int get hashCode =>
      Object.hash(title, publisher, url, publishedOn, credit, identifiers);
}

/// The record of how a story was checked before it was published.
@immutable
final class AuditStamp {
  /// Creates an audit stamp.
  const AuditStamp({
    required this.rulesPassed,
    required this.compositeScore,
    required this.verifiedClaims,
    required this.drafterModel,
    required this.auditorModels,
  });

  /// Reads an audit stamp from its wire form.
  factory AuditStamp.fromJson(JsonObject json) => AuditStamp(
    rulesPassed: json.count('rules_passed'),
    compositeScore: json.count('composite_score'),
    verifiedClaims: json.count('verified_claims'),
    drafterModel: json.text('drafter_model'),
    auditorModels: List.unmodifiable(json.texts('auditor_models')),
  );

  /// How many deterministic rules the story passed.
  final int rulesPassed;

  /// The final score, out of 100.
  final int compositeScore;

  /// How many claims were matched to a word-for-word source quote.
  final int verifiedClaims;

  /// The model that wrote the draft.
  final String drafterModel;

  /// The independent models that checked it.
  final List<String> auditorModels;

  /// The wire form.
  Map<String, Object?> toJson() => {
    'rules_passed': rulesPassed,
    'composite_score': compositeScore,
    'verified_claims': verifiedClaims,
    'drafter_model': drafterModel,
    'auditor_models': auditorModels,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuditStamp &&
          other.rulesPassed == rulesPassed &&
          other.compositeScore == compositeScore &&
          other.verifiedClaims == verifiedClaims &&
          other.drafterModel == drafterModel &&
          _stringListEquals.equals(other.auditorModels, auditorModels);

  @override
  int get hashCode => Object.hash(
    rulesPassed,
    compositeScore,
    verifiedClaims,
    drafterModel,
    Object.hashAll(auditorModels),
  );
}

/// One plain-language cancer research story, as readers receive it.
@immutable
final class Story {
  /// Creates a story.
  const Story({
    required this.id,
    required this.cancerTag,
    required this.evidenceStage,
    required this.jurisdiction,
    required this.approvalPathway,
    required this.isSupportiveCare,
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.keyTakeaways,
    required this.howItWorks,
    required this.whatsMissing,
    required this.glossary,
    required this.primarySource,
    required this.audit,
    required this.correctionNote,
    required this.updatedAt,
  });

  /// Reads a story from its wire form.
  ///
  /// Throws an `EditionFormatException` when a required field is missing or
  /// breaks the format.
  factory Story.fromJson(Object? value, {String path = ''}) {
    final json = JsonObject.of(value, path: path);
    final id = json.text('id');
    if (!isLowercaseUuid(id)) json.fail('id', 'not a lowercase UUID');
    return Story(
      id: id,
      cancerTag: json.choice('cancer_tag', CancerTag.tryParse),
      evidenceStage: json.choice('evidence_stage', EvidenceStage.tryParse),
      jurisdiction: json.choice('jurisdiction', Jurisdiction.tryParse),
      approvalPathway: json.choice(
        'approval_pathway',
        ApprovalPathway.tryParse,
      ),
      isSupportiveCare: json.flag('is_supportive_care'),
      badge: json.text('badge'),
      headline: json.text('headline'),
      whyItMatters: json.text('why_it_matters'),
      keyTakeaways: List.unmodifiable(
        json.objects('key_takeaways').map(Takeaway.fromJson),
      ),
      howItWorks: json.text('how_it_works'),
      whatsMissing: json.text('whats_missing'),
      glossary: List.unmodifiable(
        json.objects('glossary').map(GlossaryItem.fromJson),
      ),
      primarySource: PrimarySource.fromJson(json.object('primary_source')),
      audit: AuditStamp.fromJson(json.object('audit')),
      correctionNote: json.optionalText('correction_note'),
      updatedAt: json.timestamp('updated_at'),
    );
  }

  /// A lowercase UUID that never changes, even after a correction.
  final String id;

  /// The topic readers can filter by.
  final CancerTag cancerTag;

  /// The kind of evidence.
  final EvidenceStage evidenceStage;

  /// Where the finding or decision applies.
  final Jurisdiction jurisdiction;

  /// The approval route, when a regulator stated one.
  final ApprovalPathway approvalPathway;

  /// Whether the main finding is about comfort, symptoms, or daily life.
  final bool isSupportiveCare;

  /// The evidence label and topic at the top of the card.
  final String badge;

  /// One sentence that states the finding.
  final String headline;

  /// The first-layer paragraph.
  final String whyItMatters;

  /// Two or three bold-lead bullets.
  final List<Takeaway> keyTakeaways;

  /// The second-layer explanation.
  final String howItWorks;

  /// Study size, side effects, and what is not yet known.
  final String whatsMissing;

  /// Plain meanings for the clinical words in the story.
  final List<GlossaryItem> glossary;

  /// The public record the story was written from.
  final PrimarySource primarySource;

  /// How the story was checked.
  final AuditStamp audit;

  /// A correction shown with the story, or null when there is none.
  final String? correctionNote;

  /// When the story last changed.
  final DateTime updatedAt;

  /// The [badge] as it stands on a screen, where no line starts with its dot.
  String get badgeLine => badge.replaceAll(' ·', '\u00A0·');

  /// The [badge] as a voice reads it, with commas instead of middle dots.
  String get spokenBadge =>
      badge.split('·').map((part) => part.trim()).join(', ');

  /// Returns a copy with a correction note and a new update time.
  Story withCorrection({required String note, required DateTime updatedAt}) =>
      Story(
        id: id,
        cancerTag: cancerTag,
        evidenceStage: evidenceStage,
        jurisdiction: jurisdiction,
        approvalPathway: approvalPathway,
        isSupportiveCare: isSupportiveCare,
        badge: badge,
        headline: headline,
        whyItMatters: whyItMatters,
        keyTakeaways: keyTakeaways,
        howItWorks: howItWorks,
        whatsMissing: whatsMissing,
        glossary: glossary,
        primarySource: primarySource,
        audit: audit,
        correctionNote: note,
        updatedAt: updatedAt,
      );

  /// The wire form, with keys in the order the format prints them.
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
    'key_takeaways': [for (final item in keyTakeaways) item.toJson()],
    'how_it_works': howItWorks,
    'whats_missing': whatsMissing,
    'glossary': [for (final item in glossary) item.toJson()],
    'primary_source': primarySource.toJson(),
    'audit': audit.toJson(),
    'correction_note': correctionNote,
    'updated_at': formatUtcTimestamp(updatedAt),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Story &&
          other.id == id &&
          other.cancerTag == cancerTag &&
          other.evidenceStage == evidenceStage &&
          other.jurisdiction == jurisdiction &&
          other.approvalPathway == approvalPathway &&
          other.isSupportiveCare == isSupportiveCare &&
          other.badge == badge &&
          other.headline == headline &&
          other.whyItMatters == whyItMatters &&
          other.howItWorks == howItWorks &&
          other.whatsMissing == whatsMissing &&
          other.correctionNote == correctionNote &&
          _utcEpochSecond(other.updatedAt) == _utcEpochSecond(updatedAt) &&
          other.primarySource == primarySource &&
          other.audit == audit &&
          _takeawayListEquals.equals(other.keyTakeaways, keyTakeaways) &&
          _glossaryListEquals.equals(other.glossary, glossary);

  @override
  int get hashCode => Object.hash(
    id,
    cancerTag,
    evidenceStage,
    jurisdiction,
    approvalPathway,
    isSupportiveCare,
    badge,
    headline,
    whyItMatters,
    Object.hashAll(keyTakeaways),
    howItWorks,
    whatsMissing,
    Object.hashAll(glossary),
    primarySource,
    audit,
    correctionNote,
    _utcEpochSecond(updatedAt),
  );
}
