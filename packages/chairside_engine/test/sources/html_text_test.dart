import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  group('plain text', () {
    for (final (name, html, text) in [
      (
        'joins inline words',
        '<p>One <b>two</b> <i>three</i></p>',
        'One two three',
      ),
      (
        'puts each block on its own line',
        '<p>One.</p><p>Two.</p>',
        'One.\nTwo.',
      ),
      (
        'keeps list items apart',
        '<ul><li>One</li><li>Two</li></ul>',
        'One\nTwo',
      ),
      ('breaks at a line break', 'One<br>Two', 'One\nTwo'),
      (
        'closes up white space',
        '<p>  One\n\n  two\u00a0three\u2009 </p>',
        'One two three',
      ),
      ('reads entities', '<p>A &amp; B &lt; C &#x2009;D</p>', 'A & B < C D'),
      (
        'keeps table cells apart',
        '<table><tr><td>Median</td><td>8.3</td></tr><tr><td>x</td></tr></table>',
        'Median 8.3\nx',
      ),
      (
        'leaves out scripts and styles',
        '<p>One</p><script>var a = 2</script><style>p{}</style>',
        'One',
      ),
      (
        'leaves out page furniture',
        '<nav>Menu</nav><header>Top</header><p>One</p><aside>More</aside><footer>End</footer>',
        'One',
      ),
      (
        'leaves out buttons and forms',
        '<p>One</p><button>Share</button><form>Ask</form>',
        'One',
      ),
      (
        'leaves out hidden parts',
        '<p>One</p><p hidden>Two</p><p aria-hidden="true">Three</p>',
        'One',
      ),
      ('leaves out comments', '<p>One<!-- two --></p>', 'One'),
      (
        'drops characters with no width',
        '<p>me\u200bta\u00adstatic\ufeff</p>',
        'metastatic',
      ),
      ('keeps bare text', 'One', 'One'),
      ('gives nothing for nothing', '', ''),
    ]) {
      test(name, () => expect(plainText(html), text));
    }
  });

  group('raised figures', () {
    for (final (name, html, text) in [
      (
        'a power of ten keeps its meaning',
        '450 x 10<sup>6</sup> cells',
        '450 x 10^6 cells',
      ),
      ('a negative power too', '10<sup>-5</sup> cells', '10^-5 cells'),
      (
        'a power with a real minus sign',
        '10<sup>\u22125</sup> cells',
        '10^-5 cells',
      ),
      ('an area stays an area', '75 mg/m<sup>2</sup> daily', '75 mg/m2 daily'),
      ('a lowered figure stays', 'SpO<sub>2</sub> fell', 'SpO2 fell'),
      ('an ordinal ending stays', 'the 5<sup>th</sup> cycle', 'the 5th cycle'),
      (
        'a footnote mark goes',
        'in 8.3 months<sup>1</sup> of',
        'in 8.3 months of',
      ),
      (
        'several footnote marks go',
        'in people.<sup>1,2-4</sup> Next',
        'in people. Next',
      ),
      (
        'a footnote mark after a number goes',
        'rose to 74%<sup>3</sup>.',
        'rose to 74%.',
      ),
      (
        'a linked footnote mark goes',
        'months<sup><a href="#1">[1]</a></sup>.',
        'months.',
      ),
      (
        'an isotope keeps its number',
        'with <sup>177</sup>Lu-PSMA-617',
        'with 177Lu-PSMA-617',
      ),
      (
        'thousands set apart by thin spaces join up',
        '12\u2009345 people',
        '12345 people',
      ),
      ('other raised words stay', 'BRCA<sup>mut</sup>', 'BRCAmut'),
      (
        'long whitespace before ten still keeps an exponent',
        '450 x 10${' ' * 200}<sup>6</sup> cells',
        '450 x 10 ^6 cells',
      ),
      (
        'long whitespace before a length unit still keeps an exponent',
        '75 mg/m${' ' * 200}<sup>2</sup> daily',
        '75 mg/m 2 daily',
      ),
      (
        'prefixed length units keep exponents',
        '1 cm<sup>2</sup>, 2 mm<sup>2</sup>, 3 km<sup>2</sup>, 5m<sup>2</sup>, (m<sup>2</sup>)',
        '1 cm2, 2 mm2, 3 km2, 5m2, (m2)',
      ),
      (
        'numbers ending in 10 or words ending in m still drop footnotes',
        '110<sup>1</sup> 2.10<sup>2</sup> 1,10<sup>3</sup> from<sup>4</sup> acm<sup>5</sup>',
        '110 2.10 1,10 from acm',
      ),
      (
        'a start-of-string isotope keeps its mass number',
        '<sup>177</sup>Lu-PSMA-617',
        '177Lu-PSMA-617',
      ),
      (
        'a start-of-string footnote mark goes',
        '<sup>1</sup> first sentence.',
        'first sentence.',
      ),
      (
        'an end-of-string exponent stays and a trailing footnote goes',
        '10<sup>-5</sup>',
        '10^-5',
      ),
      (
        'an end-of-string footnote after space goes',
        'with <sup>177</sup>',
        'with',
      ),
    ]) {
      test(name, () => expect(plainText(html), text));
    }

    test('resolves high counts of raised tags cleanly', () {
      const unit =
          '450 x 10<sup>6</sup> cells, 75 mg/m<sup>2</sup>, '
          '<sup>177</sup>Lu-PSMA-617, note<sup>12</sup>.';
      final html = '<p>${List.filled(150, unit).join(' ')}</p>';
      final expected = List.filled(
        150,
        '450 x 10^6 cells, 75 mg/m2, 177Lu-PSMA-617, note.',
      ).join(' ');
      expect(plainText(html), expected);
    });
  });

  group('the article on a page', () {
    test('is the marked main part, without what surrounds it', () {
      expect(
        articleText('''
<html><head><title>Site</title></head><body>
<div>Cookies</div>
<main><article id="main-content">
  <header><h1>A title</h1></header>
  <aside><nav><a href="/x">Menu</a></nav></aside>
  <div><p>First.</p><h2>Safety</h2><p>Second.</p></div>
  <aside><h2>Content current as of:</h2></aside>
</article></main>
<footer>Contact</footer></body></html>'''),
        'First.\nSafety\nSecond.',
      );
    });

    test('is the main landmark when no part is named', () {
      expect(
        articleText(
          '<body><p>Before</p><div role="main"><p>One.</p></div></body>',
        ),
        'One.',
      );
    });

    test('falls back to the body', () {
      expect(articleText('<body><p>One.</p></body>'), 'One.');
    });

    test('readArticle returns both text and links in a single pass', () {
      const page = '''
<html><head><title>Site</title></head><body>
<nav><a href="/outside">Outside</a></nav>
<main><article id="main-content">
  <p>Trial NCT05550001 with 10<sup>6</sup> cells.</p>
  <p>See <a href="https://doi.org/10.5555/abc.1">paper</a> and
  <a href="/local/notes">notes</a>.</p>
</article></main>
<footer><a href="/footer">Footer</a></footer></body></html>''';
      final article = readArticle(page);
      expect(
        article.text,
        'Trial NCT05550001 with 10^6 cells.\nSee paper and notes.',
      );
      expect(article.links, ['https://doi.org/10.5555/abc.1', '/local/notes']);
      expect(articleText(page), article.text);
      expect(articleLinks(page), article.links);
    });

    test('readArticle returns empty text and links for an empty page', () {
      final article = readArticle('');
      expect(article.text, isEmpty);
      expect(article.links, isEmpty);
    });
  });

  group('shortening', () {
    test('leaves a short text alone', () {
      expect(shorten('One. Two.', 9), 'One. Two.');
    });

    test('ends after a whole sentence', () {
      expect(
        shorten('One is here. Two is here. Three.', 28),
        'One is here. Two is here.',
      );
    });

    test('ends after a whole line', () {
      expect(shorten('A heading\nAnother long line of text', 20), 'A heading');
    });

    test('ends after a whole word when there is no sentence', () {
      expect(shorten('one two three four', 12), 'one two');
    });

    test('never splits a number', () {
      expect(shorten('It rose to 12.75 in the end', 14), 'It rose to');
    });
  });
}
