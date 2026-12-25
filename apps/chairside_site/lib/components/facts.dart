import 'package:chairside_core/chairside_core.dart';

/// Writes whole micro USD as a short dollar amount, such as `$15` or `$0.75`.
String shortDollars(int microUsd) {
  final text = formatMicroUsd(microUsd);
  return text.endsWith('.000000')
      ? text.substring(0, text.length - 7)
      : text.replaceFirst(RegExp(r'0{1,4}$'), '');
}

/// The number of code rules that a story has to pass.
final int ruleCount = RuleId.values.length;

/// The number of code rules in [group].
int ruleCountFor(RuleGroup group) =>
    RuleId.values.where((rule) => rule.group == group).length;
