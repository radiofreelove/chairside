import 'package:meta/meta.dart';

import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../model/story.dart';
import 'trial_registry_record.dart';

/// What a source's terms allow Chairside to read and keep.
enum LicenseTier {
  /// Public domain. Page text may be read and kept.
  publicDomain('public_domain'),

  /// Openly licensed. Page text may be read, and is deleted after 14 days.
  openAccess('open_access'),

  /// Only the title and abstract may be read. Deleted after 14 days.
  abstractOnly('abstract_only');

  const LicenseTier(this.wire);

  /// The value used in configuration and private pipeline state.
  final String wire;

  /// Finds the tier for [wire], or null when there is none.
  static LicenseTier? tryParse(String wire) {
    for (final tier in values) {
      if (tier.wire == wire) return tier;
    }
    return null;
  }
}

/// One public record that a story could be written from.
///
/// The text stays in private pipeline state. It is never committed, logged, or
/// published.
@immutable
final class SourceRecord {
  /// Creates a source record.
  const SourceRecord({
    required this.sourceId,
    required this.authority,
    required this.title,
    required this.text,
    required this.url,
    required this.publishedOn,
    required this.identifiers,
    this.publisher = '',
    this.licenseTier = LicenseTier.abstractOnly,
    this.publicationTypes = const [],
    this.regulator,
    this.registry,
  });

  /// The id of the feed in `config/sources.json`.
  final String sourceId;

  /// How much weight the publisher carries.
  final SourceAuthority authority;

  /// The title, as published.
  final String title;

  /// The public text: an abstract, or a page in the public domain.
  final String text;

  /// The https link to the record.
  final String url;

  /// The day the record was published.
  final CalendarDate publishedOn;

  /// Public identifiers for the study.
  final SourceIdentifiers identifiers;

  /// The journal or agency.
  final String publisher;

  /// What the source's terms allow.
  final LicenseTier licenseTier;

  /// The index's own labels, such as `Randomized Controlled Trial`.
  final List<String> publicationTypes;

  /// The place whose medicines regulator published this record, or null when
  /// the publisher is not a regulator.
  final Jurisdiction? regulator;

  /// The trial's registry entry, when one is linked.
  final TrialRegistryRecord? registry;

  /// Whether the record comes from a medicines regulator.
  bool get isRegulator => regulator != null;

  /// Everything a story may take facts from, in one text.
  String get groundingText => [
    title,
    text,
    if (registry case final registry?) registry.describe(),
    'Published ${_months[publishedOn.month - 1]} ${publishedOn.day}, '
        '${publishedOn.year}.',
  ].join('\n');

  /// Returns a copy with the trial's registry entry attached.
  SourceRecord withRegistry(TrialRegistryRecord? registry) =>
      _copy(text: text, identifiers: identifiers, registry: registry);

  /// Returns a copy with what the record's own page says: its full [text], the
  /// [identifiers] found there, and the day it was first published.
  SourceRecord withPage({
    required String text,
    SourceIdentifiers? identifiers,
    CalendarDate? publishedOn,
  }) => _copy(
    text: text,
    identifiers: identifiers ?? this.identifiers,
    publishedOn: publishedOn,
    registry: registry,
  );

  SourceRecord _copy({
    required String text,
    required SourceIdentifiers identifiers,
    required TrialRegistryRecord? registry,
    CalendarDate? publishedOn,
  }) => SourceRecord(
    sourceId: sourceId,
    authority: authority,
    title: title,
    text: text,
    url: url,
    publishedOn: publishedOn ?? this.publishedOn,
    identifiers: identifiers,
    publisher: publisher,
    licenseTier: licenseTier,
    publicationTypes: publicationTypes,
    regulator: regulator,
    registry: registry,
  );

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
}
