import 'package:chairside_engine/src/docs/markdown_page.dart';
import 'package:test/test.dart';

void main() {
  test('a heading gets the same anchor that GitHub gives it', () {
    final page = MarkdownPage('''
# Chairside

## What it costs, and why
## `store: false` in a call
## Twice
## Twice
### [A link](a.md) and **strong** words
### ![A chair](chair.png) in a heading
#### snake_case and 3.1x

    ## Indented, so not a heading
```sh
## Neither is this
```
#Nor this
''');
    expect(page.anchors, {
      'chairside',
      'what-it-costs-and-why',
      'store-false-in-a-call',
      'twice',
      'twice-1',
      'a-link-and-strong-words',
      'a-chair-in-a-heading',
      'snake_case-and-31x',
    });
  });

  test('links are found with their line, and code and comments are not', () {
    final page = MarkdownPage('''
Read [the plan](plan.md#phase-one) and see ![a chair](../chair.png "A chair").
Not `[this](code.md)`, and not <!-- [this](comment.md)
either --> but [`code`](tool.md) and [spaces](<two words.md>).

```md
[not this](fence.md)
```

~~~
[nor this](tilde.md)
~~~

| [In a table](cell.md) | <https://example.com> |
''');
    expect(
      [for (final link in page.links) (link.target, link.line)],
      [
        ('plan.md#phase-one', 1),
        ('../chair.png', 1),
        ('tool.md', 3),
        ('two words.md', 3),
        ('cell.md', 13),
      ],
    );
  });

  test('links can be changed without touching anything else', () {
    final page = MarkdownPage(
      'See [a](a.md), `[a](a.md)`, and ![b](b.png "B").\n',
    );
    expect(
      page.withTargets((link) => 'https://example.com/${link.target}'),
      'See [a](https://example.com/a.md), `[a](a.md)`, and '
      '![b](https://example.com/b.png "B").\n',
    );
  });

  test('code blocks keep their label and their exact lines', () {
    final page = MarkdownPage('''
```refused hypeBreakthrough
A breakthrough.
```

- In a list:

  ```sh
  dart test
  ```

````md
```dart
nested
```
````
''');
    expect(
      [
        for (final block in page.codeBlocks)
          (block.label, block.code, block.line),
      ],
      [
        ('refused hypeBreakthrough', 'A breakthrough.', 1),
        ('sh', '  dart test', 7),
        ('md', '```dart\nnested\n```', 11),
      ],
    );
  });

  test('prose leaves out code, addresses, and comments', () {
    final page = MarkdownPage('''
Run `dart test!` now, see [the page](https://a.example/b!), <!-- done! -->
or <https://a.example/!> or https://a.example/x! today.
```sh
echo hi!
```
A last line.
''');
    final lines = page.prose.split('\n');
    expect(lines, hasLength(7));
    expect(page.prose, isNot(contains('!')));
    expect(lines[0], contains('the page'));
    expect(lines[1], endsWith('today.'));
    expect(lines[5], 'A last line.');
  });

  test('link line numbers hold at file start, newlines, CRLF, and end', () {
    expect(MarkdownPage('').links, isEmpty);

    const text =
        '[start](a.md)\n'
        '\n'
        '[after-blank](b.md)\r\n'
        'prefix [multi\nline](c.md) suffix\n'
        '[end](d.md)';
    final page = MarkdownPage(text);
    expect(
      [for (final link in page.links) (link.target, link.line)],
      [('a.md', 1), ('b.md', 3), ('c.md', 4), ('d.md', 6)],
    );

    const trailing = 'first\n[last](e.md)\n';
    final trailingPage = MarkdownPage(trailing);
    expect(
      [for (final link in trailingPage.links) (link.target, link.line)],
      [('e.md', 2)],
    );
  });

  test('prose masks targets across pages with many links', () {
    const count = 200;
    final buffer = StringBuffer();
    for (var i = 0; i < count; i++) {
      buffer.writeln('Item $i [label $i](https://example.com/item/$i!) end.');
    }
    final page = MarkdownPage(buffer.toString());
    expect(page.links, hasLength(count));
    expect(page.links.first.line, 1);
    expect(page.links.last.line, count);

    final lines = page.prose.split('\n');
    expect(lines, hasLength(count + 1));
    expect(page.prose, isNot(contains('!')));
    expect(lines[0], contains('Item 0 [label 0]'));
    expect(lines[0], endsWith('end.'));
    expect(lines[count - 1], contains('Item ${count - 1}'));
  });
}
