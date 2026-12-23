import 'package:chairside_core/chairside_core.dart';

import '../storage/story_store.dart';

/// What the owner confirms about each rehearsed story, and whether a single
/// miss is one too many.
const reviewPoints = <({String text, bool isCritical})>[
  (
    text: 'Every number, unit, and length of time matches the source.',
    isCritical: true,
  ),
  (
    text:
        'Every result belongs to the right outcome. Keeping cancer in check '
        'is never told as living longer.',
    isCritical: true,
  ),
  (
    text:
        'Every relative number has the plain group numbers with it, before '
        'the study notes.',
    isCritical: false,
  ),
  (text: 'Side effects and limits are easy to find.', isCritical: false),
  (
    text:
        'The tone is calm and the words are plain. There is no hype and no '
        'medical advice.',
    isCritical: true,
  ),
  (text: 'The source link opens this exact study.', isCritical: false),
];

/// A private worksheet with each story beside its source and a checklist.
///
/// It is one file that loads nothing and sends nothing. Its script only keeps
/// the ticks and notes in the reader's own browser.
String reviewPacketHtml(List<StoredStory> stories, {required CalendarDate on}) {
  final needed = (stories.length * 29 / 30).ceil();
  return '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Chairside review, $on</title>
<style>$_style</style>
</head>
<body>
<header>
<h1>Review of ${stories.length} rehearsed stories</h1>
<p>Made on $on. These stories were never published. Keep this file private and
out of the repository.</p>
<p>Open each source, compare, and tick every point that holds. The points in
bold must hold for all ${stories.length} stories. All six must hold for at least
$needed of them. Ticks and notes stay in this browser.</p>
<p><output>No story has all six points yet.</output></p>
</header>
<main>
${[for (final (index, it) in stories.indexed) _story(it, index + 1, stories.length)].join('\n')}
</main>
<script>$_script</script>
</body>
</html>
''';
}

String _story(StoredStory it, int number, int count) {
  final Story(:id, :primarySource, :audit) = it.story;
  final story = it.story;
  final SourceIdentifiers(:nct) = primarySource.identifiers;
  String paragraph(String title, String text) =>
      '<h3>$title</h3>\n<p>${escapeHtml(text)}</p>';
  String link(String url) =>
      '<a href="${escapeHtml(url)}">${escapeHtml(url)}</a>';
  return [
    '<article>',
    '<p>Story $number of $count, approved on ${it.approvedOn}, score '
        '${audit.compositeScore}</p>',
    '<h2>${escapeHtml(story.headline)}</h2>',
    '<p>${escapeHtml(story.badge)}</p>',
    paragraph('Why it matters', story.whyItMatters),
    '<h3>Key takeaways</h3>\n<ul>',
    for (final Takeaway(:label, :text) in story.keyTakeaways)
      '<li><strong>${escapeHtml(label)}:</strong> ${escapeHtml(text)}</li>',
    '</ul>',
    paragraph('How it works', story.howItWorks),
    paragraph('What is missing', story.whatsMissing),
    if (story.glossary.isNotEmpty) ...[
      '<h3>Glossary</h3>\n<ul>',
      for (final GlossaryItem(:term, :definition) in story.glossary)
        '<li><strong>${escapeHtml(term)}:</strong> '
            '${escapeHtml(definition)}</li>',
      '</ul>',
    ],
    '<h3>Source</h3>',
    '<p>${escapeHtml(primarySource.title)}. '
        '${escapeHtml(primarySource.publisher)}, '
        '${primarySource.publishedOn}. ${link(primarySource.url)}</p>',
    if (nct != null)
      '<p>Trial: ${link('https://clinicaltrials.gov/study/$nct')}</p>',
    '<fieldset>\n<legend>What holds</legend>',
    for (final (index, point) in reviewPoints.indexed)
      '<label><input type="checkbox" id="$id-$index"> '
          '${point.isCritical ? '<strong>${point.text}</strong>' : point.text}'
          '</label>',
    '</fieldset>',
    '<label class="note">What is wrong<textarea id="$id-note" rows="2">'
        '</textarea></label>',
    '</article>',
  ].join('\n');
}

const _style = '''

:root { color-scheme: light dark; }
body { max-width: 42rem; margin: 0 auto; padding: 1.5rem; font: 1.0625rem/1.55 system-ui, sans-serif; }
article { margin-top: 3rem; padding-top: 1.5rem; border-top: 2px solid; }
h1, h2, h3 { line-height: 1.25; }
h3 { margin-bottom: 0; font-size: 1rem; }
h3 + p, h3 + ul { margin-top: .25rem; }
a { overflow-wrap: anywhere; }
fieldset { border: 1px solid; }
fieldset label { display: grid; grid-template-columns: 1.5rem 1fr; gap: .75rem; padding: .5rem 0; }
input { width: 1.5rem; height: 1.5rem; margin: 0; }
.note { display: block; margin-top: 1rem; }
textarea { box-sizing: border-box; display: block; width: 100%; font: inherit; }
output { font-weight: 600; }
@media print { article { break-before: page; border: 0; } }
''';

const _script = '''

const shelf = 'chairside-review';
const fields = [...document.querySelectorAll('input, textarea')];
const stories = [...document.querySelectorAll('article')];
let kept = {};
try { kept = JSON.parse(localStorage.getItem(shelf)) ?? {}; } catch {}
for (const field of fields) {
  if (field.type === 'checkbox') field.checked = kept[field.id] === true;
  else field.value = kept[field.id] ?? '';
}
const count = () => {
  const done = stories.filter((story) =>
    [...story.querySelectorAll('input')].every((box) => box.checked));
  document.querySelector('output').textContent =
    done.length + ' of ' + stories.length + ' stories have all six points.';
};
count();
document.addEventListener('input', ({ target }) => {
  kept[target.id] = target.type === 'checkbox' ? target.checked : target.value;
  try { localStorage.setItem(shelf, JSON.stringify(kept)); } catch {}
  count();
});
''';
