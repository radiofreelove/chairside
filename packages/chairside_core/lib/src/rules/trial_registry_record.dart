import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

/// The public facts that a trial registry holds about one study.
@immutable
final class TrialRegistryRecord {
  /// Creates a registry record.
  const TrialRegistryRecord({
    required this.nct,
    required this.status,
    this.phases = const [],
    this.allocation,
    this.masking,
    this.enrollment,
    this.title,
  });

  /// Reads the stored form.
  factory TrialRegistryRecord.fromJson(Map<String, Object?> json) =>
      TrialRegistryRecord(
        nct: json['nct']! as String,
        status: json['status']! as String,
        phases: [
          for (final phase in json['phases']! as List<Object?>)
            phase! as String,
        ],
        allocation: json['allocation'] as String?,
        masking: json['masking'] as String?,
        enrollment: json['enrollment'] as int?,
        title: json['title'] as String?,
      );

  /// The ClinicalTrials.gov number.
  final String nct;

  /// The registry's own status word, such as `COMPLETED`.
  final String status;

  /// The registry's own phase words, such as `PHASE3`.
  final List<String> phases;

  /// How people were assigned, such as `RANDOMIZED`.
  final String? allocation;

  /// Who was kept unaware of the assignment, such as `DOUBLE` or `NONE`.
  final String? masking;

  /// How many people took part or were planned.
  final int? enrollment;

  /// The registry's title for the study.
  final String? title;

  /// Whether people were assigned at random.
  bool get isRandomized => allocation == 'RANDOMIZED';

  /// The numbers in [phases], such as 2 and 3 for a combined trial.
  Set<int> get phaseNumbers => {
    for (final phase in phases)
      if (_phaseNumber.firstMatch(phase) case final match?)
        int.parse(match[1]!),
  };

  /// The stored form.
  Map<String, Object?> toJson() => {
    'nct': nct,
    'status': status,
    'phases': phases,
    'allocation': allocation,
    'masking': masking,
    'enrollment': enrollment,
    'title': title,
  };

  /// The facts as plain sentences.
  ///
  /// The drafting model reads this text and the number checks accept it as a
  /// source, so both work from the same words.
  String describe() => [
    'ClinicalTrials.gov record $nct.',
    if (title case final title?) 'Registry title: $title.',
    'Registry status: ${_words(status)}.',
    for (final number in phaseNumbers) 'Phase $number trial.',
    if (allocation case final allocation?) 'Allocation: ${_words(allocation)}.',
    ?_maskingWords[masking],
    if (enrollment case final enrollment?) 'Enrollment: $enrollment people.',
  ].join(' ');

  static final _phaseNumber = RegExp(r'PHASE(\d)$');

  static const _maskingWords = {
    'NONE': 'Open-label: everyone knew which treatment was given.',
    'SINGLE': 'Single-blind.',
    'DOUBLE': 'Double-blind.',
    'TRIPLE': 'Double-blind.',
    'QUADRUPLE': 'Double-blind.',
  };

  static String _words(String value) =>
      value.toLowerCase().replaceAll('_', ' ');

  @override
  bool operator ==(Object other) =>
      other is TrialRegistryRecord &&
      const DeepCollectionEquality().equals(other.toJson(), toJson());

  @override
  int get hashCode => const DeepCollectionEquality().hash(toJson());
}
