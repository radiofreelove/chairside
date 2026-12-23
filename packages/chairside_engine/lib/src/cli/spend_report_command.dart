import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';

import '../pipeline/watchdog.dart';
import '../storage/spend_ledger.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// Adds up what a month has cost.
final class SpendReportCommand extends EngineCommand {
  /// Creates the command.
  SpendReportCommand(super.context) {
    argParser
      ..addOption(
        'month',
        valueHelp: 'YYYY-MM',
        help: 'The UTC month to add up. Without it, the one that is running.',
      )
      ..addFlag(
        'check-thresholds',
        negatable: false,
        help:
            'Also open an issue when the spending or one of the schedules '
            'needs a look.',
      );
  }

  @override
  String get name => 'spend-report';

  @override
  String get description =>
      'Add up what Gemini cost and how many Neurons the auditors used.';

  @override
  Future<int> run() {
    final today = CalendarDate.fromInstant(context.now());
    final running = '$today'.substring(0, 7);
    final month = argResults!.option('month') ?? running;
    if (CalendarDate.tryParse('$month-01') == null) {
      usageException('Write the month like $running.');
    }
    if (month.compareTo(running) > 0) {
      usageException('$month is still to come.');
    }
    final checks = argResults!.flag('check-thresholds');
    if (checks && month != running) {
      usageException('--check-thresholds looks at the month that is running.');
    }
    return PipelineSetup.use(context, (setup) async {
      final caps = setup.models.caps;
      await setup.prepareDatabase();
      final spent = await setup.stores.ledger.month(month);
      _printGemini(month, spent, today: month == running ? today : null);
      if (month == running) {
        context.out.writeln(
          'Warning line: ${formatMicroUsd(caps.warnMonthMicroUsd)}. '
          'Hard stop: ${formatMicroUsd(caps.perMonthMicroUsd)}.',
        );
      }
      _printNeurons(month, spent);
      if (checks) {
        await Watchdog(
          runId: setup.runId,
          stores: setup.stores,
          caps: caps,
          alerts: setup.alerts,
          now: context.now,
        ).run();
      }
      return 0;
    });
  }

  /// Prints the cost of [month]. With [today], it also looks ahead.
  void _printGemini(String month, SpendMonth spent, {CalendarDate? today}) {
    context.out.writeln(
      'Gemini in $month: ${_money(spent.microUsd)} in ${spent.calls} calls.',
    );
    if (spent.calls == 0) return;
    final (day, most) = _peak(spent.byDay);
    context.out
      ..writeln('Calls without a complete answer: ${spent.unfinishedCalls}.')
      ..writeln('Costliest day: $day with ${_money(most)}.')
      ..writeln(
        'Average on a day with calls: '
        '${_money(_share(spent.microUsd, spent.byDay.length))}.',
      );
    if (today == null) return;
    final days = DateTime.utc(today.year, today.month + 1, 0).day;
    context.out.writeln(
      'At this pace the month ends at '
      '${_money(_share(spent.microUsd * days, today.day))}.',
    );
  }

  void _printNeurons(String month, SpendMonth spent) {
    context.out.writeln('Workers AI in $month: ${spent.neurons} Neurons.');
    if (spent.neuronsByDay.isEmpty) return;
    final (day, most) = _peak(spent.neuronsByDay);
    final average = _share(spent.neurons, spent.neuronsByDay.length);
    context.out
      ..writeln('Busiest day: $day with $most Neurons.')
      ..writeln('Average on a day with calls: $average Neurons.');
  }

  static String _money(int microUsd) =>
      '$microUsd micro_usd (${formatMicroUsd(microUsd)})';

  /// [amount] divided by [parts], rounded up. Money is never a fraction here.
  static int _share(int amount, int parts) => (amount + parts - 1) ~/ parts;

  static (String, int) _peak(Map<String, int> byDay) {
    final most = byDay.values.reduce(math.max);
    return (byDay.keys.firstWhere((day) => byDay[day] == most), most);
  }
}
