import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  final source = SourceRecord(
    sourceId: 'ema_news',
    authority: SourceAuthority.nciSociety,
    title: 'A title',
    text: 'A summary.',
    url: 'https://www.ema.europa.eu/en/news/a',
    publishedOn: CalendarDate.parse('2027-01-10'),
    identifiers: const SourceIdentifiers(),
    publisher: 'European Medicines Agency',
    licenseTier: LicenseTier.openAccess,
    publicationTypes: const ['News'],
    regulator: Jurisdiction.eu,
    registry: const TrialRegistryRecord(nct: 'NCT05550001', status: 'UNKNOWN'),
  );

  test('a record can take the full text of its page', () {
    const identifiers = SourceIdentifiers(nct: 'NCT05550001');
    final full = source.withPage(text: 'The page.', identifiers: identifiers);
    expect(full.text, 'The page.');
    expect(full.identifiers, identifiers);
    expect(
      (full.sourceId, full.authority, full.title, full.url, full.publishedOn),
      (
        source.sourceId,
        source.authority,
        source.title,
        source.url,
        source.publishedOn,
      ),
    );
    expect(
      (full.publisher, full.licenseTier, full.regulator, full.registry),
      (source.publisher, source.licenseTier, source.regulator, source.registry),
    );
    expect(full.publicationTypes, source.publicationTypes);
  });

  test('and keeps its own identifiers when the page has none', () {
    final identified = source.withPage(
      text: 'x',
      identifiers: const SourceIdentifiers(doi: '10.5555/a'),
    );
    expect(identified.withPage(text: 'y').identifiers.doi, '10.5555/a');
  });

  test('and takes the day that the page was first published', () {
    final older = CalendarDate.parse('2020-10-22');
    expect(source.withPage(text: 'x', publishedOn: older).publishedOn, older);
  });
}
