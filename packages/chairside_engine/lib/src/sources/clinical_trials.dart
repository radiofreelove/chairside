import 'package:chairside_core/chairside_core.dart';

import '../http/safe_http.dart';
import '../json/json_at.dart';
import 'html_text.dart';
import 'source_visit.dart';

/// Searches ClinicalTrials.gov for trials whose results were just posted.
///
/// The listing leaves the results out, because a single trial can fill several
/// megabytes. They are read one trial at a time.
Future<List<ListedItem>> listTrialResults(
  SourceVisit visit, {
  required CalendarDate today,
}) async {
  final source = visit.source;
  final from = today.addDays(-(source.windowDays ?? 0));
  final answer = await visit.getJson(
    source.endpoint.replace(
      queryParameters: {
        ...source.parameters,
        'filter.advanced':
            '${source.query} AND AREA[ResultsFirstPostDate]RANGE[$from,MAX]',
        'sort': 'ResultsFirstPostDate:desc',
        'pageSize': '${source.maxItems}',
        'format': 'json',
        'fields':
            'IdentificationModule,StatusModule,DesignModule,ConditionsModule,'
            'DescriptionModule',
      },
    ),
  );
  final studies = jsonAt<List<Object?>>(answer, 'studies');
  if (studies == null) visit.failShape();
  return [for (final study in studies) ?_itemFrom(study, visit)];
}

ListedItem? _itemFrom(Object? study, SourceVisit visit) {
  final registry = trialRecordFrom(study);
  final title = jsonAt<String>(
    study,
    'protocolSection.identificationModule.briefTitle',
  );
  final date = CalendarDate.tryParse(
    jsonAt(
          study,
          'protocolSection.statusModule.resultsFirstPostDateStruct.date',
        ) ??
        '',
  );
  if (registry == null || title == null || date == null) return null;
  final conditions = jsonTextsAt(
    study,
    'protocolSection.conditionsModule.conditions',
  );
  final summary = _paragraphs(
    jsonAt(study, 'protocolSection.descriptionModule.briefSummary') ?? '',
  );
  final endpoint = visit.source.endpoint;
  return ListedItem(
    record: visit.record(
      title: title.trim(),
      text: [
        if (conditions.isNotEmpty) 'Conditions: ${conditions.join(', ')}.',
        ...summary,
      ].join('\n'),
      url: 'https://clinicaltrials.gov/study/${registry.nct}',
      publishedOn: date,
      identifiers: SourceIdentifiers(nct: registry.nct),
      registry: registry,
    ),
    page: endpoint.replace(
      path: '${endpoint.path}/${registry.nct}',
      queryParameters: {
        'format': 'json',
        'fields': 'OutcomeMeasuresModule,EventGroup',
      },
    ),
  );
}

final _trialNumber = RegExp(r'^NCT\d{8}$');

/// What the registry entry in decoded [study] says about its design, or null
/// when it is not a registry entry.
TrialRegistryRecord? trialRecordFrom(Object? study) {
  const identification = 'protocolSection.identificationModule';
  const design = 'protocolSection.designModule';
  final nct = jsonAt<String>(study, '$identification.nctId') ?? '';
  final status = jsonAt<String>(
    study,
    'protocolSection.statusModule.overallStatus',
  );
  if (!_trialNumber.hasMatch(nct) || status == null) return null;
  return TrialRegistryRecord(
    nct: nct,
    status: status,
    phases: jsonTextsAt(study, '$design.phases'),
    allocation: jsonAt(study, '$design.designInfo.allocation'),
    masking: jsonAt(study, '$design.designInfo.maskingInfo.masking'),
    enrollment: jsonAt(study, '$design.enrollmentInfo.count'),
    title: jsonAt<String>(study, '$identification.officialTitle')?.trim(),
  );
}

/// Adds the posted results on [page] to [record].
///
/// Gives null when no main outcome has been posted.
SourceRecord? openTrialResults(
  SourceVisit visit,
  SourceRecord record,
  FetchedPage page,
) {
  final study = visit.jsonOf(page);
  final outcomes = [
    ..._posted(study, 'PRIMARY').take(_maxPrimaryOutcomes),
    ..._posted(study, 'SECONDARY').take(_maxSecondaryOutcomes),
  ];
  if (outcomes.isEmpty) return null;
  // Long tables may lose their end, but never the side effects and deaths.
  final most = visit.source.maxTextCharacters;
  final harms = shorten(_harms(study).join('\n'), most ~/ 4);
  final results = shorten(
    [
      record.text,
      for (final outcome in outcomes) ..._describe(outcome),
    ].join('\n'),
    most - harms.length - 1,
  );
  return record.withPage(text: '$results\n$harms'.trim());
}

const _maxPrimaryOutcomes = 4;
const _maxSecondaryOutcomes = 6;

Iterable<Object?> _posted(Object? study, String type) =>
    jsonListAt(
      study,
      'resultsSection.outcomeMeasuresModule.outcomeMeasures',
    ).where(
      (outcome) =>
          jsonAt<String>(outcome, 'type') == type &&
          jsonAt<String>(outcome, 'reportingStatus') == 'POSTED',
    );

/// One outcome as sentences that keep every number next to its unit.
List<String> _describe(Object? outcome) {
  final title = _tidy(jsonAt(outcome, 'title') ?? '');
  final kind = jsonAt<String>(outcome, 'type') == 'PRIMARY'
      ? 'Primary outcome'
      : 'Secondary outcome';
  final groups = {
    for (final group in jsonListAt(outcome, 'groups'))
      jsonAt<String>(group, 'id'): _tidy(jsonAt(group, 'title') ?? ''),
  };
  final everybody = _peopleIn(outcome) ?? const {};
  return [
    for (final row in jsonListAt(outcome, 'classes'))
      for (final category in jsonListAt(row, 'categories'))
        if (_values(outcome, category, groups, _peopleIn(row) ?? everybody)
            case final values when values.isNotEmpty)
          '${[kind, title, ?_name(row), ?_name(category)].join(', ')}: ${values.join('; ')}.',
    for (final analysis in jsonListAt(outcome, 'analyses'))
      ?_analysis(analysis, title),
    if (jsonAt<String>(outcome, 'timeFrame') case final frame?)
      'Time frame for $title: ${_tidy(frame)}.',
  ];
}

/// How many people were counted in each group, or null when [part] does not
/// say. A row of a table can count fewer people than the whole outcome.
Map<String?, String?>? _peopleIn(Object? part) {
  final sizes = jsonListAt(part, 'denoms');
  if (sizes.isEmpty) return null;
  return {
    for (final size in sizes)
      if (jsonAt<String>(size, 'units')?.toLowerCase() == 'participants')
        for (final count in jsonListAt(size, 'counts'))
          jsonAt<String>(count, 'groupId'): jsonAt<String>(count, 'value'),
  };
}

String? _name(Object? row) => switch (jsonAt<String>(row, 'title')) {
  final name? when name.trim().isNotEmpty => _tidy(name),
  _ => null,
};

List<String> _values(
  Object? outcome,
  Object? category,
  Map<String?, String> groups,
  Map<String?, String?> people,
) {
  final unit = _tidy(jsonAt(outcome, 'unitOfMeasure') ?? '');
  final isCount =
      jsonAt<String>(outcome, 'paramType') == 'COUNT_OF_PARTICIPANTS';
  final spreadName = jsonAt<String>(outcome, 'dispersionType') ?? 'spread';
  return [
    for (final item in jsonListAt(category, 'measurements'))
      if (jsonAt<String>(item, 'value') case final value?)
        [
          '${groups[jsonAt<String>(item, 'groupId')] ?? 'One group'}, '
              '${_amount(value, unit, isCount ? people[jsonAt<String>(item, 'groupId')] : null)}',
          if ((
                jsonAt<String>(item, 'lowerLimit'),
                jsonAt<String>(item, 'upperLimit'),
              )
              case (final low?, final high?))
            '($spreadName, ${_figure(low)} to ${_figure(high)})',
          if (jsonAt<String>(item, 'spread') case final spread?)
            '($spreadName ${_figure(spread)})',
          if (jsonAt<String>(item, 'comment') case final comment?)
            '(${_tidy(comment)})',
        ].join(' '),
  ];
}

String _amount(String value, String unit, String? outOf) {
  if (value == 'NA') return _figure(value);
  if (outOf != null) return '$value of $outOf people';
  final share = _percentage.firstMatch(unit);
  return share == null ? '$value $unit' : '$value%${unit.substring(share.end)}';
}

final _percentage = RegExp(
  r'^(?:percentages?|percent|%)',
  caseSensitive: false,
);

String _figure(String value) => value == 'NA' ? 'not available' : value;

String? _analysis(Object? analysis, String title) {
  final name = jsonAt<String>(analysis, 'paramType');
  final value = jsonAt<String>(analysis, 'paramValue');
  if (name == null || value == null) return null;
  final level = jsonAt<String>(analysis, 'ciPctValue');
  final low = jsonAt<String>(analysis, 'ciLowerLimit');
  final high = jsonAt<String>(analysis, 'ciUpperLimit');
  final chance = jsonAt<String>(analysis, 'pValue');
  final details = [
    if (level != null && low != null && high != null)
      '$level% CI, ${_figure(low)} to ${_figure(high)}',
    if (chance != null)
      RegExp(r'^\d|^\.').hasMatch(chance) ? 'P=$chance' : 'P$chance',
  ];
  return '${_tidy(name)} for $title: $value'
      '${details.isEmpty ? '' : ' (${details.join('; ')})'}.';
}

List<String> _harms(Object? study) {
  final groups = jsonListAt(
    study,
    'resultsSection.adverseEventsModule.eventGroups',
  );
  List<String> counts(String kind) => [
    for (final group in groups)
      if ((
            jsonAt<int>(group, '${kind}NumAffected'),
            jsonAt<int>(group, '${kind}NumAtRisk'),
          )
          case (final affected?, final atRisk?) when atRisk > 0)
        '${_tidy(jsonAt(group, 'title') ?? '')}, $affected of $atRisk people',
  ];
  final serious = counts('serious');
  final deaths = counts('deaths');
  return [
    if (serious.isNotEmpty) 'Serious adverse events: ${serious.join('; ')}.',
    if (deaths.isNotEmpty) 'Deaths from any cause: ${deaths.join('; ')}.',
  ];
}

/// The registry writes Markdown and puts a backslash before special marks.
final _escaped = RegExp(r'\\([^A-Za-z0-9\s])');
final _bullet = RegExp(r'^\s*[*-]\s+');
final _spaces = RegExp(r'\s+');

List<String> _paragraphs(String text) => [
  for (final line in text.split('\n'))
    if (_tidy(line.replaceFirst(_bullet, ''), keepPeriod: true) case final tidy
        when tidy.isNotEmpty)
      tidy,
];

String _tidy(String text, {bool keepPeriod = false}) {
  final tidy = text
      .replaceAllMapped(_escaped, (match) => match[1]!)
      .replaceAll(_spaces, ' ')
      .trim();
  return keepPeriod || !tidy.endsWith('.')
      ? tidy
      : tidy.substring(0, tidy.length - 1);
}
