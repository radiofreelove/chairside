import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/facts.dart';
import '../components/inner_page.dart';
import '../components/prose.dart';
import '../launch.dart';
import '../site_inputs.dart';

/// The full method, with every number taken from the code that enforces it.
class EditorialStandardsPage extends StatelessComponent {
  /// Creates the page.
  const EditorialStandardsPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) => InnerPage(
    tokens: inputs.tokens,
    title: 'How a story is made and checked',
    lead:
        'The sources, the rules, the AI models, the scores, and the limits. '
        'Every number on this page comes from the code that enforces it.',
    sections: [
      _coverage,
      _sources(),
      _story,
      _models,
      _rules(),
      _scores(),
      _people,
      _accuracy(),
      _spending(),
      _signature,
    ],
  );

  static final _coverage = PageSection('coverage', 'What Chairside covers', [
    paragraph(
      'Chairside looks for findings that matter to people in cancer '
      'treatment: trial results, approvals, treatment guidelines, safety '
      'notices, and studies of ways to feel better during treatment.',
    ),
    paragraph(
      'It leaves out company press releases, opinion pieces, conference '
      'roundups, hospital promotion, studies without results, studies done '
      'only in animals or cells, and stories about what might cause cancer.',
    ),
    paragraph(
      'A finding can be at most $maxAgeDays days old. Guidelines and '
      'systematic reviews can be up to $maxReviewAgeDays days old. Each study '
      'appears once.',
    ),
  ]);

  PageSection _sources() {
    final registry = inputs.sources;
    return PageSection('sources', 'Where stories come from', [
      paragraph(
        'Chairside reads ${registry.sources.length} public sources. Their '
        'reuse terms were last checked on '
        '${formatLongDate(registry.checkedOn)}.',
      ),
      dl(classes: 'sources', [
        for (final sources in _byTerms(registry.sources))
          div([
            for (final source in sources) dt([.text(source.name)]),
            dd([
              p([.text(sources.first.termsSummary)]),
              if (_credit(sources.first) case final credit?) p([.text(credit)]),
              p([
                a(href: sources.first.termsUrl, [
                  .text(
                    'Reuse terms at '
                    '${Uri.parse(sources.first.termsUrl).host}',
                  ),
                ]),
              ]),
            ]),
          ]),
      ]),
      paragraph(
        'PubMed is run by the National Center for Biotechnology Information. '
        "[Read NCBI's disclaimer and copyright notice]"
        '(https://www.ncbi.nlm.nih.gov/home/about/policies/)',
      ),
      paragraph(
        'Chairside never copies an abstract and never opens a page behind a '
        'paywall. Before a story is written, its paper is looked up at '
        'Crossref and its trial at ClinicalTrials.gov, to find retractions '
        'and stopped trials.',
      ),
    ]);
  }

  /// Sources with the same terms and credit share one entry.
  static Iterable<List<SourceConfig>> _byTerms(List<SourceConfig> sources) =>
      groupBy(
        sources,
        (feed) => (feed.termsUrl, feed.termsSummary, feed.credit),
      ).values;

  /// The credit line, with words in place of what changes from story to story.
  static String? _credit(SourceConfig source) => source.credit
      ?.replaceAll('{nct}', '(number)')
      .replaceAll('{read_on}', '(date)');

  static final _story = PageSection('story', 'What a story contains', [
    paragraph(
      'The first layer is short: one sentence with the finding, a label for '
      'how settled it is, why it matters, two or three key points, and plain '
      'definitions for clinical words under ${AppCopy.glossaryHeading} when '
      'needed. It has to read at grade ${maxReadingGrade.round()} or below.',
    ),
    paragraph(
      'The study notes say how it works and what is still unknown, and list '
      'the primary source with its publisher, publication date, and clinical '
      'identifiers (NCT, PMID, DOI). The link at the end leads to the source '
      'itself.',
    ),
    paragraph(
      'When the source reports side effects or limits, one of the key points '
      'has to say so. When a story gives a relative number, such as a 38% '
      'lower risk, it also has to give the plain numbers behind it.',
    ),
  ]);

  static final _models = PageSection('models', 'Who drafts and who checks', [
    paragraph(
      '**Gemini Helium**, made by Google, sorts the candidates and writes '
      'the drafts. It gets public source text and nothing else. Every request '
      'switches off storage for later use. Google still keeps a log of each '
      'request for 55 days to look for misuse. On the paid plan that Chairside '
      'uses, it does not train on the text. '
      "[Read Google's rules](https://aistudio.google.com/docs/usage-policies)",
    ),
    paragraph(
      '**Llama 4 Scout**, made by Meta, splits each draft into claims and has '
      'to copy a word-for-word quote from the source for every one. Code then '
      'confirms that the quote is really there.',
    ),
    paragraph(
      '**Mistral Small 3.1**, made by Mistral AI, reads the draft as a '
      'skeptical health editor. It looks for overstatement, missing harms, '
      'jargon, and anything that sounds like medical advice.',
    ),
    paragraph(
      'The two checking models run on Cloudflare. Cloudflare does not keep '
      'the text after the answer and does not train on it. '
      "[Read Cloudflare's rules]"
      '(https://developers.cloudflare.com/workers-ai/platform/data-usage/)',
    ),
    paragraph(
      'If one of the two is out of service, a named backup takes its place: '
      'Llama 3.3 for quotes, and gpt-oss-20b from OpenAI for balance. If '
      'either check raises an objection, the story is not published.',
    ),
  ]);

  static PageSection _rules() => PageSection('rules', 'What the code checks', [
    paragraph(
      '$ruleCount rules run without AI, and a story has to pass every one.',
    ),
    _table(
      captionId: 'rules-table',
      caption: 'The $ruleCount code rules in five groups',
      headings: const ['Group', 'Rules', 'What they look at'],
      rows: [
        (
          'Before drafting',
          '${ruleCountFor(RuleGroup.beforeDrafting)}',
          'The kind of source, its age, repeats, retractions, and stopped '
              'trials.',
        ),
        (
          'Structure',
          '${ruleCountFor(RuleGroup.structure)}',
          'Length, reading level, unexplained abbreviations, and an exact '
              'match of the source link.',
        ),
        (
          'Language',
          '${ruleCountFor(RuleGroup.language)}',
          'No hype, no talk of battles, and no unfinished text.',
        ),
        (
          'Facts',
          '${ruleCountFor(RuleGroup.grounding)}',
          'Every number and unit, what was measured, who was compared, which '
              'way the result points, and any claim that people lived longer.',
        ),
        (
          'Balance and edition',
          '${ruleCountFor(RuleGroup.balanceAndEdition)}',
          'At least one harm, limit, or open question, agreement between the '
              'checks, the score, and the mix of stories.',
        ),
      ],
    ),
  ]);

  static PageSection _scores() => PageSection(
    'scores',
    'How a story is scored',
    [
      paragraph(
        'Each story gets four scores. The code, the drafting model, and the '
        'second checking model each give their own, and the lowest one counts.',
      ),
      _table(
        captionId: 'scores-table',
        caption: 'The least a story needs in each score',
        headings: const ['Score', 'Least', 'What it asks'],
        rows: const [
          (
            'Evidence',
            '$minEvidenceScore out of $maxAxisScore',
            'How strong is the kind of study or decision?',
          ),
          (
            'Clarity',
            '$minClarityScore out of $maxAxisScore',
            'Can a tired reader follow it the first time?',
          ),
          (
            'Hope that holds up',
            '$minHopeScore out of $maxAxisScore',
            'Is the good news real, and is its size plain?',
          ),
          (
            'Use to patients',
            'No floor of its own',
            'Does it matter to someone in treatment?',
          ),
          (
            'All four together',
            '$minCompositeScore out of ${maxAxisScore * 4}',
            'Is it good enough to publish?',
          ),
        ],
      ),
      paragraph(
        'A small gain in an early measure, such as tumor growth, gets at most '
        '$surrogateHopeScore points for hope, so it is not published on that '
        'alone.',
      ),
      paragraph(
        'An edition holds up to ${Edition.maxStories} stories. Up to '
        '$supportiveCarePlaces places are kept for findings about living with '
        'treatment when such stories are waiting.',
      ),
    ],
  );

  static final _people = PageSection('people', 'What people do', [
    paragraph(
      'No person reads each story before it is published. People write the '
      'rules, and a human editor steps in when:',
    ),
    bullets(const [
      'A source is retracted. Software takes the story down first, and the '
          'editor writes the public note.',
      'A paper gets an unclear notice, such as an expression of concern, or '
          'its trial is paused.',
      'An FDA approval or safety alert fails a check. The draft stays '
          'unpublished while the editor looks.',
      'A reader or a clinician reports an error.',
      'Spending or a technical failure stops the run.',
    ]),
    paragraph(
      'Every Monday, software looks up each published study again. '
      '[See corrections and retractions](/corrections)',
    ),
  ]);

  PageSection _accuracy() {
    final record = inputs.launch.calibration;
    return PageSection('accuracy', 'How often it is right', [
      if (record == null)
        paragraph(
          'Before anything is published automatically, a person compares at '
          'least ${CalibrationRecord.minStories} stories with their sources, '
          'line by line. That review has not been finished, so there is no '
          'figure to show yet. The result will stand here, with any errors.',
        )
      else ...[
        paragraph(
          'A person compared ${record.stories} stories with their sources, '
          'line by line, and finished on '
          '${formatLongDate(record.finishedOn)}. '
          '**${record.stories - record.storiesWithErrors} of '
          '${record.stories}** had no factual error.',
        ),
        paragraph(
          'Automatic publishing started after that review. Errors found since '
          'then are listed under [corrections](/corrections).',
        ),
      ],
    ]);
  }

  static PageSection _spending() {
    const caps = SpendCaps.standard;
    return PageSection('spending', 'Spending limits', [
      paragraph(
        'Before each request to Gemini, code adds up the most it could cost. '
        'It stops at ${shortDollars(caps.perCallMicroUsd)} a request, '
        '${shortDollars(caps.perDayMicroUsd)} a day, and '
        '${shortDollars(caps.perMonthMicroUsd)} a month. Google enforces a '
        r'separate limit of $20 a month. The checking models run within the '
        'free daily allowance from Cloudflare.',
      ),
      paragraph(
        'When a limit is reached, no new story is written and the last '
        'edition stays in place.',
      ),
    ]);
  }

  static final _signature = PageSection(
    'signature',
    'How the app knows an edition is real',
    [
      paragraph(
        'Each edition is signed with a private key. The app holds the '
        'matching public key, and it refuses an edition that was changed on '
        'the way or that is older than the one you already have.',
      ),
    ],
  );

  static Component _table({
    required String captionId,
    required String caption,
    required List<String> headings,
    required List<(String, String, String)> rows,
  }) => div(
    classes: 'table-scroll',
    attributes: {
      'role': 'region',
      'tabindex': '0',
      'aria-labelledby': captionId,
    },
    [
      table([
        Component.element(
          tag: 'caption',
          id: captionId,
          children: [.text(caption)],
        ),
        thead([
          tr([
            for (final heading in headings)
              th(attributes: const {'scope': 'col'}, [.text(heading)]),
          ]),
        ]),
        tbody([
          for (final (name, amount, meaning) in rows)
            tr([
              th(attributes: const {'scope': 'row'}, [.text(name)]),
              td(classes: 'amount', [.text(amount)]),
              td([.text(meaning)]),
            ]),
        ]),
      ]),
    ],
  );
}
