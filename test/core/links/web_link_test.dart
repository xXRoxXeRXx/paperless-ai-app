import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/links/web_link.dart';

void main() {
  group('parseWebLink', () {
    test('takes http and https links with a host, in any case', () {
      for (final href in [
        'https://portal.example.com/c/1017',
        'http://portal.example.com',
        'HTTPS://Portal.Example.com/a?b=c',
        '  https://portal.example.com  ',
      ]) {
        expect(parseWebLink(href), isNotNull, reason: href);
      }
      expect(
        parseWebLink(' https://portal.example.com/x '),
        Uri.parse('https://portal.example.com/x'),
      );
    });

    test('refuses other schemes', () {
      for (final href in [
        'intent://scan/#Intent;scheme=zxing;package=com.example;end',
        'file:///data/data/io.github.xxroxxerxx.paperless_ai/files/x',
        'javascript:alert(1)',
        'tel:+491234567',
        'mailto:someone@example.com',
        'myapp://open/thing',
        'ftp://files.example.com/a',
      ]) {
        expect(parseWebLink(href), isNull, reason: href);
      }
    });

    test('refuses links without a host and texts that are no link', () {
      for (final href in [
        null,
        '',
        'https://',
        'https:///path',
        'portal.example.com',
        '/relative/path',
        'not a link',
      ]) {
        expect(parseWebLink(href), isNull, reason: '$href');
      }
    });
  });

  group('isWebLink', () {
    test('holds only for http and https links with a host', () {
      expect(isWebLink(Uri.parse('https://example.com')), isTrue);
      expect(isWebLink(Uri.parse('HTTP://example.com')), isTrue);
      expect(isWebLink(Uri.parse('intent://example.com')), isFalse);
      expect(isWebLink(Uri.parse('file:///etc/hosts')), isFalse);
      expect(isWebLink(Uri.parse('https:///path')), isFalse);
    });
  });
}
