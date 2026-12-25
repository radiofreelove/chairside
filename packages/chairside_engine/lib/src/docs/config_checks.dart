import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/codegen.dart' show designTokensPath;

import '../ai/ai_models.dart';
import 'repository_files.dart';

const _designPath = 'docs/design-system.md';
const _listingPath = 'config/app_store_listing.json';
const _modelsPath = 'config/ai_models.json';
const _sourcesPath = 'config/sources.json';

/// Every place where the settings break a limit, or where a document tells
/// something else than the settings and the code.
List<String> configAndDocParity(RepositoryFiles files) => [
  ..._appCopy(files),
  ..._colors(files),
  ..._listing(files),
  ..._models(files),
  ..._documents(files),
];

/// The table of the app's words in the design document.
List<String> _appCopy(RepositoryFiles files) {
  final page = files.text(_designPath);
  final listed = {
    for (final row in RegExp(
      r'^\| `(\w+)` \| (.*) \|$',
      multiLine: true,
    ).allMatches(_section(page, 'Words')))
      row[1]!: row[2]!,
  };
  // Nobody can tell the two kinds of spaces apart on a page.
  String plain(String words) => words.replaceAll('\u00A0', ' ');
  return [
    for (final MapEntry(key: name, value: words) in AppCopy.all.entries)
      if (listed[name] != plain(words))
        '$_designPath should hold this row: | `$name` | ${plain(words)} |',
    for (final name in listed.keys)
      if (!AppCopy.all.containsKey(name))
        '$_designPath lists $name, which the app does not have.',
  ];
}

/// The color tables in the design document, one row for each color.
List<String> _colors(RepositoryFiles files) {
  final tokens = files.settings(designTokensPath, DesignTokens.parse);
  final rows = {
    for (final role in PaletteColor.values)
      role.wire: [
        for (final id in PaletteId.values) tokens.palettes[id]![role],
      ],
    for (final surface in WebSurface.values)
      surface.wire: [
        for (final id in PaletteId.values) tokens.webPalettes[id]![surface],
      ],
  };
  final page = _section(files.text(_designPath), 'Colors');
  return [
    for (final MapEntry(key: name, value: colors) in rows.entries)
      if ('| `$name` | ${colors.map((color) => '`${color.hex}`').join(' | ')} |'
          case final row when !page.contains('\n$row\n'))
        '$_designPath should hold this row: $row',
  ];
}

/// The part of [page] under the second-level heading [title].
String _section(String page, String title) {
  final start = page.indexOf('\n## $title\n');
  if (start < 0) return '';
  final end = page.indexOf('\n## ', start + 1);
  return page.substring(start, end < 0 ? page.length : end);
}

/// What App Store Connect would refuse, and what the plan promises.
List<String> _listing(RepositoryFiles files) => files.settings(
  _listingPath,
  (text) => [
    for (final problem in _listingProblems(JsonObject.of(jsonDecode(text))))
      '$_listingPath: $problem',
  ],
);

List<String> _listingProblems(JsonObject listing) {
  const mostCharacters = {
    'name': 30,
    'subtitle': 30,
    'promotional_text': 170,
    'description': 4000,
  };
  final keywords = listing.text('keywords');
  final bytes = utf8.encode(keywords).length;
  final words = keywords.split(',');
  final alreadyFound = _wordsOf(
    '${listing.text('name')} ${listing.text('subtitle')}',
  );
  return [
    for (final MapEntry(key: field, value: most) in mostCharacters.entries)
      if (listing.text(field).length case final length when length > most)
        '$field has $length characters. Apple allows $most.',
    if (bytes > 100) 'keywords has $bytes bytes. Apple allows 100.',
    if (utf8.encode(listing.text('review_notes')).length > 4000)
      'review_notes is longer than the 4000 bytes that Apple allows.',
    if (keywords.contains(' ')) 'keywords: Leave out the spaces.',
    if (words.toSet().length < words.length) 'keywords: A word is there twice.',
    for (final word in words)
      if (alreadyFound.contains(word))
        'keywords: The name or the subtitle already holds "$word".',
    for (final field in [
      ...mostCharacters.keys,
      'keywords',
      'review_notes',
    ]) ...[
      for (final words in _selling(listing.text(field)))
        '$field: "$words" sells instead of telling.',
      for (final problem in houseStyleProblems(listing.text(field)))
        '$field: $problem',
    ],
    if (listing.text('app_privacy_label') != 'Data Not Collected')
      'app_privacy_label has to be Data Not Collected.',
    if (listing.text('primary_category') != 'News')
      'primary_category has to be News.',
  ];
}

Set<String> _wordsOf(String text) => {
  for (final word in RegExp('[a-z]+').allMatches(text.toLowerCase())) word[0]!,
};

/// Superlatives and hype. The rules for stories know most of them; the last
/// words belong to advertising only.
Iterable<String> _selling(String text) sync* {
  for (final finding in checkLanguage(text, field: 'listing')) {
    yield finding.excerpt ?? finding.rule.name;
  }
  for (final match in RegExp(
    r'\b(?:best|#1|number one|leading|most trusted|ultimate|perfect|amazing|'
    r'unique|world-class|guaranteed)\b',
    caseSensitive: false,
  ).allMatches(text)) {
    yield match[0]!;
  }
}

/// The spending limits. The code never goes above its own caps, and the file
/// must not promise anything else.
List<String> _models(RepositoryFiles files) {
  final (caps, neurons) = files.settings(_modelsPath, (text) {
    AiModels.parse(text);
    final json = JsonObject.of(jsonDecode(text));
    return (
      json.object('gemini_spend_caps_micro_usd'),
      json.object('cloudflare_neuron_budget'),
    );
  });
  const most = SpendCaps.standard;
  const mostNeurons = NeuronBudgetCaps.standard;
  final limits = [
    ('per call', 'per_call_hard_stop_micro_usd', most.perCallMicroUsd),
    ('daily', 'daily_hard_stop_micro_usd', most.perDayMicroUsd),
    ('monthly', 'monthly_hard_stop_micro_usd', most.perMonthMicroUsd),
  ];
  return [
    for (final (name, key, allowed) in limits)
      if (caps.count(key) case final amount when amount > allowed)
        '$_modelsPath: The $name stop is $amount micro-dollars. '
            'The most that is allowed is $allowed.',
    if (neurons.count('daily_soft_stop_neurons') > mostNeurons.softStopNeurons)
      '$_modelsPath: The daily stop for the auditors is above '
          '${mostNeurons.softStopNeurons} Neurons.',
  ];
}

/// Names and numbers that a document has to hold.
List<String> _documents(RepositoryFiles files) {
  final models = files.settings(_modelsPath, AiModels.parse);
  final needed = {
    'docs/editorial-rules.md': [for (final rule in RuleId.values) rule.name],
    'docs/autonomous-pipeline.md': [
      for (final source
          in files.settings(_sourcesPath, SourceRegistry.parse).sources)
        source.id,
    ],
    'docs/ai-use.md': {
      models.triage.modelId,
      models.draft.modelId,
      for (final auditor in [models.quoteAuditor, models.editorialAuditor])
        for (final model in auditor.models) model.modelId,
    },
    'docs/spending-caps.md': [
      for (final amount in [
        SpendCaps.standard.perCallMicroUsd,
        SpendCaps.standard.perDayMicroUsd,
        SpendCaps.standard.warnMonthMicroUsd,
        SpendCaps.standard.perMonthMicroUsd,
        NeuronBudgetCaps.standard.softStopNeurons,
        NeuronBudgetCaps.standard.dailyFreeQuotaNeurons,
      ])
        _withCommas(amount),
    ],
  };
  final problems = <String>[];
  for (final MapEntry(key: path, value: names) in needed.entries) {
    final content = files.text(path);
    for (final name in names) {
      if (!content.contains(name)) problems.add('$path does not name $name.');
    }
  }
  return problems;
}

String _withCommas(int amount) =>
    '$amount'.replaceAllMapped(RegExp(r'(?<=\d)(?=(?:\d{3})+$)'), (_) => ',');
