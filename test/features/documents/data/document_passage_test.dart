import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_passage.dart';

void main() {
  group('DocumentPassage', () {
    test('isEmpty is true when neither valid page nor snippet is set', () {
      expect(const DocumentPassage().isEmpty, isTrue);
      expect(const DocumentPassage(page: 0, snippet: '   ').isEmpty, isTrue);
      expect(const DocumentPassage(page: 2).isEmpty, isFalse);
      expect(const DocumentPassage(snippet: 'Invoice 123').isEmpty, isFalse);
    });
  });

  group('passageSearchPatterns', () {
    test('returns empty list for blank or ellipsis-only snippets', () {
      expect(passageSearchPatterns(''), isEmpty);
      expect(passageSearchPatterns('   \n\t  '), isEmpty);
      expect(passageSearchPatterns('... … ...'), isEmpty);
    });

    test('strips mark tags, decodes entities, trims ellipses, and matches '
        'across PDF line breaks', () {
      final patterns = passageSearchPatterns(
        '… Annual water <mark>consumption</mark> &amp; fees 40 EUR ...',
      );

      expect(patterns, isNotEmpty);
      const pdfPageText = 'Header\nAnnual water\nconsumption  & fees\n40 EUR';
      expect(patterns.first.hasMatch(pdfPageText), isTrue);
    });

    test('escapes regex metacharacters in the snippet', () {
      final patterns = passageSearchPatterns(
        'Total (net): 120.50 EUR [paid] + VAT',
      );

      expect(patterns, isNotEmpty);
      expect(
        patterns.first.hasMatch('Total (net): 120.50 EUR [paid] + VAT'),
        isTrue,
      );
      expect(
        patterns.first.hasMatch('Total net: 120X50 EUR paid VAT'),
        isFalse,
      );
    });

    test('prefers the highlighted region in a long snippet and provides a '
        'shorter fallback pattern', () {
      final patterns = passageSearchPatterns(
        'Lorem ipsum dolor sit amet consectetur adipiscing elit sed do '
        'eiusmod tempor <mark>IBAN DE89 3704 0044</mark> incididunt ut '
        'labore et dolore magna aliqua',
      );

      expect(patterns.length, greaterThanOrEqualTo(2));
      expect(
        patterns.first.hasMatch('IBAN DE89\n3704 0044 incididunt ut labore et'),
        isTrue,
      );
      // Fallback is shorter and still matches the highlighted core even when
      // surrounding OCR text differs.
      expect(patterns.last.hasMatch('IBAN DE89 3704 0044'), isTrue);
    });

    test('for a long snippet without mark tags, produces an opening excerpt '
        'and a shorter fallback', () {
      final patterns = passageSearchPatterns(
        'The tenant agrees to pay the monthly rent of one thousand euros '
        'on the third business day of each calendar month.',
      );

      expect(patterns.length, 2);
      expect(
        patterns.first.hasMatch('The tenant agrees to pay the monthly rent'),
        isTrue,
      );
      expect(patterns.last.hasMatch('The tenant agrees to'), isTrue);
    });

    test(
      'keeps the contextual excerpt when punctuation touches a mark tag',
      () {
        final patterns = passageSearchPatterns(
          'Annual water <mark>consumption</mark>, 40 EUR due on March 14',
        );

        expect(patterns.length, 2);
        expect(
          patterns.first.hasMatch('consumption, 40 EUR due on March 14'),
          isTrue,
        );
        expect(patterns.last.hasMatch('consumption'), isTrue);
      },
    );
  });
}
