import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  for (final (indexed, name) in [
    ('PloS one', 'PLOS ONE'),
    ('PLoS medicine', 'PLOS Medicine'),
    ('BMJ (Clinical research ed.)', 'The BMJ'),
    ('BMC cancer', 'BMC Cancer'),
    ('NEJM evidence', 'NEJM Evidence'),
    ('Neuro-oncology', 'Neuro-Oncology'),
    (
      'European journal of cancer (Oxford, England : 1990)',
      'European Journal of Cancer',
    ),
    ('', ''),
  ]) {
    test('"$indexed" is written "$name"', () {
      expect(journalName(indexed), name);
    });
  }
}
