import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/rule_sources.dart';

Set<RuleId> rulesFor(SourceRecord source) => {
  for (final finding in checkPrefilter(source)) finding.rule,
};

void main() {
  void blocks(RuleId rule, List<SourceRecord> records) {
    for (final source in records) {
      expect(
        rulesFor(source),
        contains(rule),
        reason: '${source.title} | ${source.text}',
      );
    }
  }

  void passes(List<SourceRecord> records) {
    for (final source in records) {
      expect(
        rulesFor(source),
        isEmpty,
        reason: '${source.title} | ${source.text}',
      );
    }
  }

  test('ordinary trial records pass', () {
    passes([record(), lungTrial, immatureTrial]);
  });

  test('errata and corrections are blocked', () {
    blocks(RuleId.prefilterErratumOrCorrection, [
      record(title: 'Erratum: A study medicine for symptoms'),
      record(title: 'Correction to: Zelvorafine in lung cancer'),
      record(title: 'Correction: Zelvorafine in lung cancer'),
      record(title: 'Corrigendum to "Zelvorafine in lung cancer"'),
      record(title: 'Author Correction: Zelvorafine in lung cancer'),
      record(title: 'Retraction: Zelvorafine in lung cancer'),
      record(title: 'RETRACTED: Zelvorafine in lung cancer'),
      record(title: 'Expression of Concern: Zelvorafine in lung cancer'),
      record(publicationTypes: ['Journal Article', 'Published Erratum']),
      record(publicationTypes: ['Retracted Publication']),
    ]);
    passes([record(title: 'Correction of anemia in adults with cancer')]);
  });

  test('commentary and opinion are blocked', () {
    blocks(RuleId.prefilterCommentaryOrOpinion, [
      record(publicationTypes: ['Editorial']),
      record(publicationTypes: ['Comment']),
      record(publicationTypes: ['Journal Article', 'Letter']),
      record(title: 'Commentary: What the zelvorafine trial means'),
      record(title: 'Reply to Lee and colleagues'),
      record(title: 'Letter to the editor about zelvorafine'),
      record(title: 'Viewpoint: Rethinking trial design'),
      record(
        title:
            'Comment on "Quenlivatinib after surgery for kidney cancer: a '
            'randomized phase 3 trial"',
      ),
    ]);
    passes([
      record(title: 'Patient perspectives on symptoms: a randomized trial'),
      record(publicationTypes: ['Randomized Controlled Trial']),
    ]);
  });

  group('press releases', () {
    test('wires, tickers, and investor language are blocked', () {
      blocks(RuleId.prefilterPressRelease, [
        record(text: 'BOSTON, Jan. 10 /PRNewswire/ $plainTrialText'),
        record(text: 'BOSTON (BUSINESS WIRE) $plainTrialText'),
        record(text: 'BOSTON (GLOBE NEWSWIRE) $plainTrialText'),
        record(text: 'Example Bio (Nasdaq: EXBI) said so. $plainTrialText'),
        record(text: 'Example Bio (NYSE: EXB) said so. $plainTrialText'),
        record(text: '$plainTrialText This has forward-looking statements.'),
        record(text: 'Example Bio today announced results. $plainTrialText'),
        record(url: 'https://www.prnewswire.com/news-releases/example.html'),
        record(url: 'https://www.globenewswire.com/en/news-release/1'),
      ]);
    });

    test('a regulator may announce its own decision', () {
      const text =
          'The U.S. Food and Drug Administration today announced the approval '
          'of a study medicine for adults with cancer. $plainTrialText';
      passes([fdaRecord(title: 'FDA approves a study medicine', text: text)]);
      blocks(RuleId.prefilterPressRelease, [
        fdaRecord(
          title: 'FDA approves a study medicine',
          text: '$text (NASDAQ: EXBI)',
        ),
      ]);
    });
  });

  test('hubs and roundups are blocked', () {
    blocks(RuleId.prefilterHubOrRoundup, [
      record(title: 'FDA Roundup: January 8, 2027'),
      record(title: 'This week in cancer research'),
      record(title: 'Highlights from the annual oncology meeting'),
      record(title: 'Meeting highlights from the human medicines committee'),
      record(title: 'Year in review: cancer care'),
      record(title: 'Top cancer stories of 2026'),
      record(
        title:
            'Oncology (Cancer)/Hematologic Malignancies Approval Notifications',
      ),
      record(title: 'In case you missed it: January research news'),
    ]);
    passes([record(title: 'A year of exercise after colon cancer treatment')]);
  });

  test('administrative notices are blocked', () {
    blocks(RuleId.prefilterAdministrative, [
      record(title: 'NCI names new deputy director'),
      record(title: 'Jane Example appointed to lead oncology office'),
      record(title: 'Public workshop on endpoints in cancer trials'),
      record(title: 'Advisory committee meeting announcement'),
      record(title: 'Funding opportunity for cancer researchers'),
      record(title: 'Request for applications: symptom science'),
      record(title: 'Draft guidance for industry on oncology trials'),
      record(title: 'Fiscal year 2027 budget proposal'),
      record(title: 'Webinar: applying for cancer grants'),
    ]);
    passes([
      record(title: 'A meeting-based walking program for adults with cancer'),
    ]);
  });

  test('hospital promotion is blocked', () {
    blocks(RuleId.prefilterHospitalPromotion, [
      record(title: 'Example Health opens new cancer center'),
      record(text: '$plainTrialText Call today to schedule an appointment.'),
      record(text: 'We are ranked among the best hospitals. $plainTrialText'),
      record(text: 'Named a top-ranked cancer center. $plainTrialText'),
      record(
        text:
            'It is the first hospital in the region to offer it. '
            '$plainTrialText',
      ),
    ]);
    passes([record(text: 'Fifteen hospitals took part. $plainTrialText')]);
  });

  test('cancer risk scares are blocked', () {
    blocks(RuleId.prefilterEpidemiologyScare, [
      record(title: 'Popular snack causes cancer, study says'),
      record(title: 'Night shifts linked to higher risk of breast cancer'),
      record(title: 'Sweetener associated with increased risk of cancer'),
      record(text: 'The additive is carcinogenic. $plainTrialText'),
      record(title: 'Cancer-causing chemical found in shampoo'),
      record(title: 'Red meat raises the risk of bowel cancer'),
    ]);
    passes([
      record(
        text:
            'The medicine was linked to a higher risk of bleeding than '
            'placebo. $plainTrialText',
      ),
      fdaRecord(
        title: 'FDA adds a warning about second cancers after a cell therapy',
        text:
            'The treatment was associated with an increased risk of a second '
            'blood cancer. $plainTrialText',
      ),
      record(
        text:
            'Obesity is associated with a higher risk of breast cancer '
            'recurrence. $plainTrialText',
      ),
    ]);
  });

  test('a long page may mention a cause of cancer further down', () {
    const aside = 'Genes in cancer-causing viruses gave the first clue.';
    SourceRecord page(String text, [LicenseTier? tier]) => record(
      sourceId: 'nci_cancer_currents',
      text: text,
      licenseTier: tier ?? LicenseTier.publicDomain,
    );
    passes([page('$plainTrialText $plainTrialText $plainTrialText $aside')]);
    blocks(RuleId.prefilterEpidemiologyScare, [
      page('$plainTrialText $aside'),
      page(
        '$plainTrialText $plainTrialText $plainTrialText $aside',
        LicenseTier.abstractOnly,
      ),
    ]);
  });

  test('protocols without results are blocked', () {
    blocks(RuleId.prefilterProtocolWithoutResults, [
      record(title: 'A walking program during chemotherapy: study protocol'),
      record(title: 'Protocol for a randomized trial of zelvorafine'),
      record(title: 'Rationale and design of the EXAMPLE trial'),
      record(title: 'Trial in progress: zelvorafine in lung cancer'),
      record(
        text:
            'Patients will be randomized to a study medicine or placebo. The '
            'primary end point will be quality of life at 12 weeks. We will '
            'enroll 300 adults with cancer at 12 hospitals over two years and '
            'follow them until the final visit is complete.',
      ),
      for (final plan in [
        'A total of 212 patients will be enrolled at 60 hospitals.',
        'This is a randomized trial that will be performed at one hospital.',
        'The trial will recruit 74 adults.',
      ])
        record(text: '$plan The results of an earlier trial led to this one.'),
      record(
        title: 'Breathing exercises for people with lung cancer',
        text:
            'This is a protocol for a Cochrane review (intervention). The '
            'objectives are as follows: To evaluate the benefits and harms of '
            'breathing exercises in people with lung cancer who feel short of '
            'breath, and to compare them with usual care, a study medicine, or '
            'a placebo.',
      ),
    ]);
    passes([
      record(
        text:
            '$plainTrialText Patients will be followed for survival, and the '
            'results so far were significant.',
      ),
      record(
        text:
            '$plainTrialText The results held for a year. A larger study will '
            'compare two doses.',
      ),
    ]);
  });

  test('animal and laboratory studies are blocked', () {
    blocks(RuleId.prefilterAnimalOrCellLineOnly, [
      record(
        title: 'Zelvorafine slows tumors in mice',
        text:
            'Mice bearing patient-derived xenografts received zelvorafine or '
            'a vehicle for four weeks. Tumors grew more slowly in treated '
            'animals. In vitro, the compound reduced growth in lung cancer '
            'cell lines and organoids. The findings point to a pathway that '
            'deserves more study in the laboratory over the coming years.',
      ),
    ]);
    passes([
      record(
        text:
            '$plainTrialText Earlier work in mice pointed to the same '
            'pathway.',
      ),
    ]);
  });

  test('paywall teasers are blocked', () {
    final words = List.filled(39, 'word').join(' ');
    blocks(RuleId.prefilterPaywallTeaser, [
      record(text: words),
      record(text: '$plainTrialText Subscribe to continue reading.'),
      record(text: '$plainTrialText Log in to read the full article.'),
      record(text: '$plainTrialText Purchase access to this article.'),
    ]);
    expect(
      rulesFor(record(text: '$words word')),
      isNot(contains(RuleId.prefilterPaywallTeaser)),
    );
  });

  group('round-3 press wire and protocol cases', () {
    test('syndicated press releases are blocked across common cues', () {
      blocks(RuleId.prefilterPressRelease, [
        record(url: 'https://ir.halvotaxelbio.com/news/phase-3'),
        record(
          url: 'https://www.halvotaxelbio.com/investor-relations/release-1',
        ),
        record(
          text:
              '$plainTrialText\nAbout Halvotaxel Therapeutics, Inc. '
              'Halvotaxel develops cancer medicines.',
        ),
        record(text: '$plainTrialText Investor Contact: Jane Example.'),
        record(
          title:
              'Halvotaxel Therapeutics announces positive top-line phase 3 '
              'results',
        ),
        record(
          text:
              'Halvotaxel Bio announces today that patients improved in the '
              'trial. $plainTrialText',
        ),
        record(
          text:
              'Halvotaxel Bio, NASDAQ: HTX and TSX: HTX, reported results. '
              '$plainTrialText',
        ),
        record(
          text: '$plainTrialText This release has forward looking statements.',
        ),
        record(
          sourceId: 'nci_news_releases',
          text: 'Halvotaxel Bio announced today results. $plainTrialText',
        ),
      ]);
      passes([
        record(
          sourceId: 'nci_news_releases',
          text:
              'The National Cancer Institute today announced a new clinical '
              'study. $plainTrialText',
        ),
      ]);
    });

    test('present-tense, shielded, recruiting, and power-only protocols stop', () {
      blocks(RuleId.prefilterProtocolWithoutResults, [
        record(
          text:
              'Patients are randomly assigned 1:1 to zorvatinib or placebo. '
              'Enrollment of 300 patients is planned across 25 hospitals. The '
              'primary endpoint is progression-free survival measured every '
              'eight weeks until the cancer grows or spreads.',
        ),
        record(
          text:
              'This phase 3 trial will evaluate zorvatinib in adults with lung '
              'cancer. In an earlier phase 2 trial, progression-free survival '
              'was longer with zorvatinib (hazard ratio, 0.62).',
        ),
        record(
          text:
              'Recruitment status: Recruiting. Estimated enrollment: 300 '
              'adults with advanced lung cancer across 20 hospitals in the '
              'United States and Canada. Participants take zorvatinib once '
              'daily by mouth or matching placebo until progression, with '
              'scans every 12 weeks.',
          registry: const TrialRegistryRecord(
            nct: 'NCT05551234',
            status: 'RECRUITING',
            phases: ['PHASE3'],
            allocation: 'RANDOMIZED',
          ),
        ),
        record(
          title: 'Zorvatinib after surgery for colon cancer',
          text:
              'Trial in progress. Adults with colon cancer after surgery are '
              'randomized to zorvatinib or placebo across 40 hospitals. '
              'The primary measure is disease-free survival at three years, '
              'with follow-up visits every six months.',
        ),
        record(
          text:
              'A sample size of 300 adults gives 90 percent power to detect a '
              'hazard ratio of 0.70 at a two-sided alpha of 0.05. Patients are '
              'allocated 1:1 to zorvatinib or standard therapy across 30 '
              'centers.',
        ),
      ]);
      passes([
        record(
          text:
              'A sample size of 300 adults gave 90 percent power to detect a '
              'hazard ratio of 0.70. Median follow-up was 24 months, and '
              'progression-free survival was significantly longer with '
              'zorvatinib (hazard ratio, 0.58). $plainTrialText',
        ),
      ]);
    });
  });
}
