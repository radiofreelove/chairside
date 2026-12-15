import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:test/test.dart';

void main() {
  group('dollarsToMicros', () {
    test('converts and rounds', () {
      expect(dollarsToMicros(25), 25000000);
      expect(dollarsToMicros(0.0000004), 0);
      expect(dollarsToMicros(0.0000006), 1);
      expect(dollarsToMicros(1.5), 1500000);
    });

    test('rejects negative and non-finite amounts', () {
      expect(() => dollarsToMicros(-1), throwsArgumentError);
      expect(() => dollarsToMicros(double.nan), throwsArgumentError);
      expect(() => dollarsToMicros(double.infinity), throwsArgumentError);
    });
  });

  group('formatUsd', () {
    test('keeps six decimals under one cent', () {
      expect(formatUsd(0), r'$0.000000');
      expect(formatUsd(123), r'$0.000123');
      expect(formatUsd(9999), r'$0.009999');
    });

    test('uses two decimals from one cent up, with carry', () {
      expect(formatUsd(10000), r'$0.01');
      expect(formatUsd(25000000), r'$25.00');
      expect(formatUsd(1994999), r'$1.99');
      expect(formatUsd(1995000), r'$2.00');
      expect(formatUsd(39999999), r'$40.00');
    });

    test('shows negatives', () {
      expect(formatUsd(-2500000), r'-$2.50');
    });
  });
}
