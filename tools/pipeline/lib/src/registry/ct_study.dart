/// Reading ClinicalTrials.gov API v2 study records.
library;

import 'package:chairside_model/chairside_model.dart';

import '../text/html_text.dart';

/// The fields the pipeline asks ClinicalTrials.gov for.
const ctStudyFields = [
  'protocolSection.identificationModule',
  'protocolSection.statusModule',
  'protocolSection.descriptionModule.briefSummary',
  'protocolSection.conditionsModule',
  'protocolSection.designModule',
  'protocolSection.outcomesModule.primaryOutcomes',
  'resultsSection.outcomeMeasuresModule',
];

/// Trial statuses that quarantine a candidate.
const quarantinedTrialStatuses = {'TERMINATED', 'WITHDRAWN', 'SUSPENDED'};

/// The parts of a study record the pipeline uses.
final class CtStudy {
  const CtStudy({
    required this.nct,
    required this.title,
    required this.status,
    required this.phases,
    required this.conditions,
    required this.primaryOutcomes,
    this.officialTitle,
    this.whyStopped,
    this.enrollment,
    this.enrollmentType,
    this.briefSummary,
    this.resultsFirstPosted,
    this.lastUpdatePosted,
    this.primaryResults = const [],
  });

  final String nct;
  final String title;
  final String? officialTitle;

  /// For example `COMPLETED` or `TERMINATED`.
  final String status;
  final String? whyStopped;
  final List<String> phases;
  final List<String> conditions;
  final int? enrollment;
  final String? enrollmentType;
  final String? briefSummary;

  /// Each primary outcome's measure, with its time frame.
  final List<String> primaryOutcomes;

  /// The day results were first posted. A date the registry gives only to
  /// the month is left null rather than guessed.
  final CalendarDate? resultsFirstPosted;

  /// The last update date exactly as the registry writes it, which may be a
  /// month alone.
  final String? lastUpdatePosted;

  /// Plain-text lines for posted primary outcome results.
  final List<String> primaryResults;

  String get url => 'https://clinicaltrials.gov/study/$nct';

  bool get quarantined => quarantinedTrialStatuses.contains(status);

  /// Parses one study object, or returns null when it has no valid NCT
  /// number or title.
  static CtStudy? fromJson(Map<String, Object?> json) {
    final protocol = _map(json['protocolSection']);
    final identification = _map(protocol?['identificationModule']);
    final nct = _string(identification?['nctId'])?.toUpperCase();
    final title = _string(identification?['briefTitle']);
    if (nct == null || !RegExp(r'^NCT\d{8}$').hasMatch(nct) || title == null) {
      return null;
    }
    final statusModule = _map(protocol?['statusModule']);
    final design = _map(protocol?['designModule']);
    final enrollment = _map(design?['enrollmentInfo']);
    final description = _map(protocol?['descriptionModule']);
    final conditions = _map(protocol?['conditionsModule']);
    final outcomes = _map(protocol?['outcomesModule']);
    final results = _map(
      _map(json['resultsSection'])?['outcomeMeasuresModule'],
    );
    return CtStudy(
      nct: nct,
      title: title,
      officialTitle: _string(identification?['officialTitle']),
      status: _string(statusModule?['overallStatus']) ?? 'UNKNOWN',
      whyStopped: _string(statusModule?['whyStopped']),
      phases: _strings(design?['phases']),
      conditions: _strings(conditions?['conditions']),
      enrollment: enrollment?['count'] is int
          ? enrollment!['count'] as int
          : null,
      enrollmentType: _string(enrollment?['type']),
      briefSummary: _string(description?['briefSummary']),
      primaryOutcomes: [
        for (final outcome in _maps(outcomes?['primaryOutcomes']))
          if (_string(outcome['measure']) case final measure?)
            switch (_string(outcome['timeFrame'])) {
              final frame? => '$measure (time frame: $frame)',
              null => measure,
            },
      ],
      resultsFirstPosted: _date(statusModule?['resultsFirstPostDateStruct']),
      lastUpdatePosted: _string(
        _map(statusModule?['lastUpdatePostDateStruct'])?['date'],
      ),
      primaryResults: _primaryResults(results),
    );
  }

  /// The record as plain text for drafting: what the registry says, with
  /// nothing added.
  String toPublicText() {
    final lines = <String>[
      'ClinicalTrials.gov record $nct.',
      if (officialTitle != null) 'Official title: $officialTitle',
      'Overall status: $status.',
      if (phases.isNotEmpty) 'Phase: ${phases.join(', ')}.',
      if (enrollment != null)
        'Enrollment: $enrollment${enrollmentType == null ? '' : ' (${enrollmentType!.toLowerCase()})'}.',
      if (conditions.isNotEmpty) 'Conditions: ${conditions.join('; ')}.',
      if (briefSummary != null) 'Brief summary: $briefSummary',
      if (primaryResults.isNotEmpty) ...[
        'Posted results for primary outcomes:',
        ...primaryResults,
      ],
    ];
    return tidyText(lines.join('\n'));
  }

  /// The labeled registry summary stored with a candidate and shown to the
  /// model as data.
  String toRegistryMetadata() {
    final lines = <String>[
      'nct: $nct',
      'overall_status: $status',
      if (whyStopped != null) 'why_stopped: $whyStopped',
      if (phases.isNotEmpty) 'phase: ${phases.join(', ')}',
      if (enrollment != null)
        'enrollment: $enrollment${enrollmentType == null ? '' : ' ${enrollmentType!.toLowerCase()}'}',
      for (final outcome in primaryOutcomes) 'primary_outcome: $outcome',
      if (resultsFirstPosted != null)
        'results_first_posted: $resultsFirstPosted',
      if (lastUpdatePosted != null) 'last_update_posted: $lastUpdatePosted',
    ];
    return lines.join('\n');
  }
}

/// At most this many primary outcomes and groups are written out.
const _maxOutcomes = 3;
const _maxGroups = 4;

List<String> _primaryResults(Map<String, Object?>? module) {
  final lines = <String>[];
  var count = 0;
  for (final measure in _maps(module?['outcomeMeasures'])) {
    if (_string(measure['type']) != 'PRIMARY') continue;
    if (++count > _maxOutcomes) break;
    final title = _string(measure['title']) ?? 'Primary outcome';
    final unit = _string(measure['unitOfMeasure']);
    final param = _string(measure['paramType'])?.toLowerCase();
    final frame = _string(measure['timeFrame']);
    final groups = <String, String>{};
    for (final group in _maps(measure['groups'])) {
      final id = _string(group['id']);
      if (id != null) groups[id] = _string(group['title']) ?? id;
    }
    final values = <String>[];
    for (final measurementClass in _maps(measure['classes'])) {
      for (final category in _maps(measurementClass['categories'])) {
        for (final value in _maps(category['measurements'])) {
          if (values.length >= _maxGroups) break;
          final group = groups[_string(value['groupId'])] ?? 'Group';
          final number = _string(value['value']);
          if (number == null) continue;
          final low = _string(value['lowerLimit']);
          final high = _string(value['upperLimit']);
          final range = low != null && high != null ? ' ($low to $high)' : '';
          values.add('$group: $number${unit == null ? '' : ' $unit'}$range');
        }
      }
    }
    final analyses = [
      for (final analysis in _maps(measure['analyses']).take(2))
        [
          if (_string(analysis['paramType']) case final type?)
            if (_string(analysis['paramValue']) case final value?)
              '$type $value',
          if (_string(analysis['ciLowerLimit']) case final low?)
            if (_string(analysis['ciUpperLimit']) case final high?)
              '${_string(analysis['ciPctValue']) ?? '95'}% CI $low to $high',
          if (_string(analysis['pValue']) case final p?) 'p-value $p',
        ].join(', '),
    ].where((text) => text.isNotEmpty);
    lines.add(
      [
        '$title${param == null ? '' : ' ($param)'}'
            '${frame == null ? '' : ', time frame: $frame'}.',
        if (values.isNotEmpty) '${values.join('; ')}.',
        for (final analysis in analyses) 'Analysis: $analysis.',
      ].join(' '),
    );
  }
  return lines;
}

Map<String, Object?>? _map(Object? value) =>
    value is Map<String, Object?> ? value : null;

Iterable<Map<String, Object?>> _maps(Object? value) =>
    value is List<Object?> ? value.whereType<Map<String, Object?>>() : const [];

String? _string(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<String> _strings(Object? value) =>
    value is List<Object?> ? value.whereType<String>().toList() : const [];

CalendarDate? _date(Object? struct) {
  final text = _string(_map(struct)?['date']);
  return text == null ? null : CalendarDate.tryParse(text);
}
