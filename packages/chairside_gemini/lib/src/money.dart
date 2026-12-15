/// Money is handled as whole micro-dollars (one millionth of a US dollar)
/// so that totals never drift through floating-point rounding.
library;

/// Micro-dollars in one US dollar.
const int microsPerDollar = 1000000;

/// Converts whole dollars to micro-dollars.
int dollarsToMicros(num dollars) {
  if (dollars.isNaN || dollars.isInfinite || dollars < 0) {
    throw ArgumentError.value(
      dollars,
      'dollars',
      'must be a finite, non-negative amount',
    );
  }
  return (dollars * microsPerDollar).round();
}

/// Formats micro-dollars as US dollars, for example `$0.000123` or `$25.00`.
///
/// Amounts under one cent keep six decimal places so that a single small
/// call is still visible; larger amounts use two.
String formatUsd(int micros) {
  final negative = micros < 0;
  final abs = micros.abs();
  final whole = abs ~/ microsPerDollar;
  final fraction = abs % microsPerDollar;
  final String text;
  if (abs < 10000) {
    text = '$whole.${fraction.toString().padLeft(6, '0')}';
  } else {
    final cents = (fraction + 5000) ~/ 10000;
    final carry = cents ~/ 100;
    text = '${whole + carry}.${(cents % 100).toString().padLeft(2, '0')}';
  }
  return '${negative ? '-' : ''}\$$text';
}
