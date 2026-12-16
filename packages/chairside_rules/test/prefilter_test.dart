import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

final _substance =
    'In this randomized phase 3 trial, 640 adult patients receiving '
    'chemotherapy were assigned to the added medicine or placebo. The '
    'primary end point was complete response, defined as no vomiting and no '
    'rescue medication during the five days after chemotherapy. Complete '
    'response occurred in 68 percent of patients in the added-medicine group '
    'and 52 percent in the placebo group.';

Candidate _candidate({
  String title = 'Added medicine for chemotherapy nausea: a randomized trial',
  String? text,
  String url = 'https://example.org/journal/article/123',
  List<String> types = const [],
}) => Candidate(
  url: url,
  title: title,
  publicText: text ?? _substance,
  publicationTypes: types,
);

PrefilterReason? _reason(Candidate c) => prefilter(c).reason;

void main() {
  test('keeps a human study with substantive public text', () {
    final result = prefilter(_candidate());
    expect(result.kept, isTrue);
    expect(result.matched, isNull);
  });

  final drops = <PrefilterReason, List<Candidate>>{
    PrefilterReason.erratumOrCorrection: [
      _candidate(title: 'Erratum: Added medicine for chemotherapy nausea'),
      _candidate(title: 'Correction to: Added medicine for nausea'),
      _candidate(title: 'Notice of retraction: a nausea trial'),
      _candidate(types: ['Published Erratum']),
    ],
    PrefilterReason.commentaryOrOpinion: [
      _candidate(title: 'Editorial: what the nausea trial means'),
      _candidate(title: 'Invited commentary on a nausea trial'),
      _candidate(title: 'Letter to the editor regarding nausea control'),
      _candidate(types: ['Comment']),
    ],
    PrefilterReason.pressRelease: [
      _candidate(url: 'https://www.prnewswire.com/news-releases/x-123.html'),
      _candidate(url: 'https://feeds.businesswire.com/x'),
      _candidate(
        text:
            'Example Therapeutics, Inc. (Nasdaq: EXMP) today announced '
            'results. $_substance',
      ),
      _candidate(
        text:
            '$_substance This release contains forward-looking '
            'statements.',
      ),
    ],
    PrefilterReason.hubOrRoundup: [
      _candidate(title: 'Oncology news roundup: December'),
      _candidate(title: 'Highlights from the winter meeting'),
      _candidate(
        title:
            'Oncology (Cancer) / Hematologic Malignancies '
            'Approval & Safety Notifications',
      ),
      _candidate(url: 'https://example.org/news/tag/lung-cancer'),
      _candidate(url: 'https://example.org/topics/breast/'),
    ],
    PrefilterReason.administrative: [
      _candidate(title: 'Call for abstracts: winter oncology meeting'),
      _candidate(title: 'Society appoints new chief medical officer'),
      _candidate(title: 'Institute to host webinar on survivorship'),
      _candidate(title: 'Center receives \$2 million grant for research'),
    ],
    PrefilterReason.hospitalPromotion: [
      _candidate(text: '$_substance Request an appointment with our team.'),
      _candidate(title: 'Our hospital now offers proton therapy'),
      _candidate(title: 'Cancer center named a top hospital again'),
    ],
    PrefilterReason.epidemiologyScare: [
      _candidate(title: 'Everyday snack linked to higher cancer risk'),
      _candidate(title: 'Night shifts may raise the risk of breast cancer'),
      _candidate(title: 'This common chemical is carcinogenic, study says'),
      _candidate(title: 'Cancer rates are soaring in young adults'),
    ],
    PrefilterReason.protocolWithoutResults: [
      _candidate(title: 'Study protocol for a randomized nausea trial'),
      _candidate(title: 'Rationale and design of the EXAMPLE-1 trial'),
      _candidate(types: ['Clinical Trial Protocol']),
      _candidate(title: 'EXAMPLE-1 Protocol: a phase 3 randomized trial'),
      _candidate(
        text:
            'This is a protocol for a Cochrane Review (intervention). The '
            'objectives are as follows: to assess the benefits and harms of '
            'an added medicine for nausea in adults receiving chemotherapy. '
            '$_substance',
      ),
    ],
    PrefilterReason.animalOrCellLineOnly: [
      _candidate(
        title: 'A new compound slows tumor growth in mice',
        text:
            'Xenograft models showed slower tumor growth with the compound '
            'than with vehicle. ${'Tumor volume fell over 21 days. ' * 6}',
      ),
      _candidate(
        title: 'Drug response in cell lines',
        text:
            'In vitro, three cell lines responded to treatment. '
            '${'Signal pathways were measured. ' * 8}',
      ),
    ],
    PrefilterReason.paywallTeaser: [
      _candidate(
        text:
            'Patients in a phase 3 trial had less nausea. '
            'Subscribe to read the full article.',
      ),
      _candidate(text: 'Patients had less nausea in a phase 3 trial.'),
    ],
  };

  test('covers all ten categories', () {
    expect(drops.keys.toSet(), PrefilterReason.values.toSet());
  });

  for (final MapEntry(key: reason, value: candidates) in drops.entries) {
    for (final (i, candidate) in candidates.indexed) {
      test('drops ${reason.id} example ${i + 1}', () {
        final result = prefilter(candidate);
        expect(result.reason, reason, reason: result.matched);
        expect(result.kept, isFalse);
        expect(result.matched, isNotNull);
      });
    }
  }

  group('keeps', () {
    final kept = {
      'results presented at a meeting': _candidate(
        title:
            'Phase 3 results presented at the annual meeting show less '
            'nausea',
      ),
      'a human study that mentions earlier mouse work': _candidate(
        text: 'Earlier studies in mice suggested a benefit. $_substance',
      ),
      'a study of lower risk': _candidate(
        title: 'Added medicine lowered the risk of nausea',
      ),
      'a correctional facility study by its words alone': _candidate(
        title: 'Cancer screening for people in correctional facilities',
      ),
      'a perspective in the body text only': _candidate(
        text: 'From the patient perspective, $_substance',
      ),
      'a review that mentions its protocol later on': _candidate(
        title: 'Added medicine for nausea: a systematic review',
        text: '$_substance This is a protocol for a review update.',
      ),
      'a protocol named without a colon': _candidate(
        title: 'Adherence to a fasting protocol during chemotherapy',
      ),
    };
    for (final MapEntry(key: name, value: candidate) in kept.entries) {
      test(name, () => expect(_reason(candidate), isNull));
    }
  });

  test('a public text of exactly 40 words is enough', () {
    final text = '${List.filled(39, 'patients').join(' ')} trial.';
    expect(_reason(_candidate(text: text)), isNull);
    final short = '${List.filled(38, 'patients').join(' ')} trial.';
    expect(_reason(_candidate(text: short)), PrefilterReason.paywallTeaser);
  });

  test(
    'erratum takes precedence over commentary publication types and titles',
    () {
      final byType = _candidate(
        title: 'Added medicine trial',
        types: ['Comment', 'Published Erratum'],
      );
      expect(_reason(byType), PrefilterReason.erratumOrCorrection);

      final byTitleAndType = _candidate(
        title: 'Erratum: Added medicine for chemotherapy nausea',
        types: ['Editorial'],
      );
      expect(_reason(byTitleAndType), PrefilterReason.erratumOrCorrection);
    },
  );

  test(
    'drops preclinical studies mentioning human cell lines or xenografts',
    () {
      final cellLine = _candidate(
        title: 'Drug X suppresses human cancer cell lines and mouse xenografts',
        text:
            'We treated human breast cancer cell lines in vitro and implanted '
            'human tumor xenografts into mice. '
            '${'Tumor volume was measured weekly in each mouse group. ' * 6}',
      );
      expect(_reason(cellLine), PrefilterReason.animalOrCellLineOnly);

      final randomizedMice = _candidate(
        title: 'Drug X slows tumor growth in a randomized mouse study',
        text:
            'Mice were randomized into four treatment groups and given vehicle '
            'or drug X. '
            '${'Tumor volume was measured twice a week over four weeks. ' * 6}',
      );
      expect(_reason(randomizedMice), PrefilterReason.animalOrCellLineOnly);
    },
  );
}
