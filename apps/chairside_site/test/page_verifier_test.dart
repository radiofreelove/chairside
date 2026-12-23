import 'dart:convert';

import 'package:test/test.dart';

import 'support/page_verifier.dart';

const _page = '''
<!DOCTYPE html>
<html lang="en">
<head>
<title>A page</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="description" content="This is a page that has a description of a good length.">
<link rel="canonical" href="https://readchairside.com/page">
<meta property="og:url" content="https://readchairside.com/page">
<meta property="og:title" content="A page">
<meta property="og:description" content="This is a page that has a description of a good length.">
<meta property="og:image" content="https://readchairside.com/social-card.png">
<meta property="og:image:alt" content="A window.">
</head>
<body>
<a class="skip-link" href="#main">Skip to the main content</a>
<header><nav aria-label="Main"><a href="/">Home</a></nav></header>
<main id="main"><h1>A page</h1><h2>A part</h2>
<fieldset><legend>Look</legend>
<input type="radio" id="a" name="look"><label for="a">Daylight</label>
</fieldset>
<svg aria-hidden="true"></svg>
<p>Plain words.</p></main>
<footer><p>The end.</p></footer>
</body>
</html>
''';

List<String> _problems(String page) => PageVerifier({
  '/index.html': utf8.encode(page),
  '/page.html': utf8.encode(page),
  '/social-card.png': utf8.encode('x'),
}).problemsOf('/page.html');

void main() {
  test('finds nothing wrong with a good page', () {
    expect(_problems(_page), isEmpty);
  });

  // Each case breaks the good page in one way and names the words that the
  // report must hold. It proves that a clean report means something.
  for (final (name, from, to, report) in [
    ('a script', '<p>Plain', '<script></script><p>Plain', 'script'),
    ('a script address', 'href="/"', 'href="javascript:x"', 'script address'),
    ('an inline style', '<p>Plain', '<p style="color:red">Plain', 'style'),
    ('an event handler', '<p>Plain', '<p onclick="x()">Plain', 'onclick'),
    ('a style element', '</head>', '<style>a{}</style></head>', '<style>'),
    ('a base address', '</head>', '<base href="/"></head>', '<base>'),
    ('a frame', '<p>Plain', '<iframe></iframe><p>Plain', '<iframe>'),
    ('no language', ' lang="en"', '', 'English'),
    ('no title', '<title>A page</title>', '', 'title'),
    ('no zooming', 'scale=1"', 'scale=1, maximum-scale=1"', 'zooming'),
    (
      'a wrong canonical address',
      'com/page">\n<meta',
      'com/x">\n<meta',
      'ical',
    ),
    (
      'a hidden page',
      '</head>',
      '<meta name="robots" content="noindex"></head>',
      'hides',
    ),
    ('two top headings', '<h2>A part</h2>', '<h1>B</h1>', '2 <h1>'),
    ('a skipped heading level', '<h2>A part</h2>', '<h3>A part</h3>', 'jumps'),
    ('an empty heading', '<h2>A part</h2>', '<h2> </h2>', 'is empty'),
    ('no main part', '<main id="main">', '<div id="main">', '<main>'),
    ('no skip link', 'class="skip-link"', '', 'skip'),
    ('a repeated id', '<h2>', '<h2 id="a">', 'repeats'),
    ('a label for nothing', 'for="a"', 'for="b"', 'does not exist'),
    ('a control without a label', '<label for="a">', '<label>', 'no label'),
    ('a choice outside a group', '<legend>Look</legend>', '', 'named group'),
    ('a changed tab order', '<h2>', '<h2 tabindex="3">', 'tab order'),
    ('an unnamed drawing', '<svg aria-hidden="true">', '<svg>', 'drawing'),
    ('a dead link', 'href="/"', 'href="/gone"', 'no file'),
    ('a link that redirects', 'href="/"', 'href="/page.html"', 'no file'),
    ('a dead place', 'href="/"', 'href="/#gone"', 'no place'),
    (
      'a link that is not https',
      'href="/"',
      'href="http://a.example/"',
      'safe',
    ),
    (
      'a full address in place of a link inside the site',
      'href="/"',
      'href="https://readchairside.com/"',
      'inside the site',
    ),
    ('a vague link', '>Home<', '>Read more<', 'read more'),
    ('a new window', 'href="/"', 'href="/" target="_blank"', 'new window'),
    ('a long dash', 'Plain words', 'Plain \u2014 words', 'long dash'),
    ('a curly quote', 'Plain words', 'Plain \u201cwords\u201d', 'curly'),
    ('an exclamation mark', 'Plain words', 'Plain words!', 'exclamation'),
    ('a curly quote in a hidden text', '="A window."', '="A \u2019."', 'curly'),
    ('an unnamed section', '<p>Plain', '<section></section><p>Plain', 'name'),
  ]) {
    test('finds $name', () {
      expect(_page, contains(from));
      expect(
        _problems(_page.replaceFirst(from, to)),
        contains(contains(report)),
      );
    });
  }

  test('wants the not-found page to stay out of search engines', () {
    final verifier = PageVerifier({'/404.html': utf8.encode(_page)});
    expect(
      verifier.problemsOf('/404.html'),
      containsAll([contains('canonical address'), contains('may list')]),
    );
  });
}
