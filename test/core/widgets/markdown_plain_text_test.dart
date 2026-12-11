import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/widgets/markdown_plain_text.dart';

void main() {
  test('emphasis, code and heading markers go, their text stays', () {
    expect(
      markdownToPlainText(
        '## Totals\n\nYou paid **40 EUR** for *water*, ~~50~~ `IBAN DE00`.',
      ),
      'Totals\n\nYou paid 40 EUR for water, 50 IBAN DE00.',
    );
  });

  test('a table becomes one line of Header: value pairs per row', () {
    expect(
      markdownToPlainText(
        'Open bills:\n\n'
        '| Bill | Due | Amount |\n'
        '| --- | --- | ---: |\n'
        '| **Water** | 2026-03-14 | 40 EUR |\n'
        '| Power |  | 60 EUR |\n',
      ),
      'Open bills:\n\n'
      'Bill: Water · Due: 2026-03-14 · Amount: 40 EUR\n'
      'Bill: Power · Amount: 60 EUR',
    );
  });

  test('a cell without a header keeps just its value', () {
    expect(
      markdownToPlainText('|  | Cost |\n| --- | --- |\n| Water | 40 |'),
      'Water · Cost: 40',
    );
  });

  test('lists keep a bullet or their number, nested ones indented', () {
    expect(
      markdownToPlainText(
        '- Water\n  - March\n- Power\n\n3. First\n4. Second\n\n'
        '- [x] Paid\n- [ ] Open',
      ),
      '• Water\n  • March\n• Power\n\n3. First\n4. Second\n\n'
      '• ☑ Paid\n• ☐ Open',
    );
  });

  test('a link keeps its address after its text, once', () {
    expect(
      markdownToPlainText(
        'See [the bill](https://example.com/b) or https://example.com/c.',
      ),
      'See the bill (https://example.com/b) or https://example.com/c.',
    );
  });

  test('quotes, code blocks, rules and images stay readable', () {
    expect(
      markdownToPlainText(
        '> Due in March\n> **soon**\n\n```\nIBAN DE00 *1*\n```\n\n---\n\n'
        '![Scan of the bill](https://example.com/x.png)',
      ),
      '> Due in March\n> soon\n\nIBAN DE00 *1*\n\n———\n\nScan of the bill',
    );
  });

  test('Source markers, entities, escapes and raw HTML stay as text', () {
    expect(
      markdownToPlainText(
        'Paid 40 EUR [1][2] &amp; tax \\*not bold\\* <b>raw</b> 5 < 6 & 7.',
      ),
      'Paid 40 EUR [1][2] & tax *not bold* <b>raw</b> 5 < 6 & 7.',
    );
  });

  test('a line break inside a paragraph stays a line break', () {
    expect(markdownToPlainText('Water  \nPower'), 'Water\nPower');
  });

  test('plain text without Markdown passes unchanged', () {
    expect(markdownToPlainText('You paid 40 EUR.'), 'You paid 40 EUR.');
    expect(markdownToPlainText(''), '');
  });
}
