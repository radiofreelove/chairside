/// The last runs, source health and this month's Gemini spend.
library;

import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/format.dart';
import '../ui/loader.dart';
import '../ui/theme.dart';

/// The monthly spend lines in config/gemini_models.json, in dollars. A test
/// checks they match the file.
abstract final class SpendLines {
  /// Scheduled runs pause.
  static const pauseScheduled = 25;

  /// Every Gemini call stops.
  static const stopAll = 30;

  /// The hard cap set on the Google Cloud project.
  static const projectCap = 40;
}

class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) => DeskLoader<HealthReport>(
    load: (desk) => desk.health(),
    builder: (context, report, reload) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Health', style: headlineStyle(context)),
              ),
            ),
            IconButton(
              tooltip: 'Reload',
              onPressed: reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _Spend(micros: report.spendMicros),
        const SizedBox(height: 20),
        _section(context, 'Recent runs'),
        if (report.runs.isEmpty) const Text('No runs yet.'),
        for (final run in report.runs) _RunTile(run: run),
        const SizedBox(height: 20),
        _section(context, 'Sources'),
        for (final source in report.sources) _SourceTile(source: source),
      ],
    ),
  );

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _Spend extends StatelessWidget {
  const _Spend({required this.micros});

  final int micros;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dollarsSpent = micros / 1000000;
    final state = dollarsSpent >= SpendLines.stopAll
        ? 'Every Gemini call is stopped until next month.'
        : dollarsSpent >= SpendLines.pauseScheduled
        ? 'Scheduled runs are paused; editor requests still work.'
        : 'Under every line.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gemini spend this month (UTC): ${dollars(micros)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Semantics(
              label:
                  '${dollars(micros)} of the ${SpendLines.projectCap} dollar '
                  'project cap',
              child: LinearProgressIndicator(
                value: (dollarsSpent / SpendLines.projectCap).clamp(0, 1),
                minHeight: 10,
                color: dollarsSpent >= SpendLines.pauseScheduled
                    ? findingRed
                    : scheme.primary,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Lines: \$${SpendLines.pauseScheduled} pauses scheduled runs, '
              '\$${SpendLines.stopAll} stops every call, '
              '\$${SpendLines.projectCap} is the Google Cloud cap. $state',
            ),
            Text(
              'Estimated from the desk\'s cost ledger at list prices; Cloud '
              'Billing is the final word.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _RunTile extends StatelessWidget {
  const _RunTile({required this.run});

  final RunRow run;

  @override
  Widget build(BuildContext context) {
    final counts = [
      for (final MapEntry(:key, :value) in run.counts.entries)
        '${key.replaceAll('_', ' ')} $value',
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        switch (run.status) {
          'succeeded' => Icons.check_circle_outline,
          'running' => Icons.timelapse,
          _ => Icons.error_outline,
        },
        color: run.status == 'succeeded' || run.status == 'running'
            ? Theme.of(context).colorScheme.primary
            : findingRed,
      ),
      title: Text(
        '${run.job} ${run.status}, ${utcTime(run.startedAt)}',
        style: monoStyle(context, size: 14),
      ),
      subtitle: Text(
        [
          ?run.stopReason,
          if (counts.isNotEmpty) counts.join(', '),
          if (run.spendMicros > 0) 'spend ${dollars(run.spendMicros)}',
          if (run.githubRunId case final id?) 'GitHub run $id',
        ].join('. '),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source});

  final SourceRow source;

  @override
  Widget build(BuildContext context) {
    final failing = source.consecutiveFailures > 0;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        !source.enabled
            ? Icons.pause_circle_outline
            : failing
            ? Icons.warning_amber
            : Icons.check,
        color: failing ? findingRed : null,
      ),
      title: Text('${source.name} (${source.lane})'),
      subtitle: Text(
        [
          if (!source.enabled) 'turned off',
          'last success ${utcTime(source.lastSuccessAt)}',
          if (source.lastItemCount case final n?) '$n items',
          if (failing)
            '${source.consecutiveFailures} failure'
                '${source.consecutiveFailures == 1 ? '' : 's'} in a row: '
                '${source.lastError ?? 'no message'}',
        ].join(', '),
      ),
    );
  }
}
