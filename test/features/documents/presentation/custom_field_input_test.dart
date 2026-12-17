import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/presentation/custom_field_format.dart';
import 'package:paperless_ai/features/documents/presentation/custom_field_input.dart';

void main() {
  group('parseCustomFieldNumber', () {
    test('reads whole numbers and either decimal separator', () {
      expect(parseCustomFieldNumber('12'), 12);
      expect(parseCustomFieldNumber('-3'), -3);
      expect(parseCustomFieldNumber('2.5'), 2.5);
      expect(parseCustomFieldNumber(' 2,5 '), 2.5);
    });

    test('refuses thousands separators and anything else', () {
      expect(parseCustomFieldNumber('1.234,50'), isNull);
      expect(parseCustomFieldNumber('1 000'), isNull);
      expect(parseCustomFieldNumber('12 €'), isNull);
      expect(parseCustomFieldNumber(''), isNull);
    });

    test('refuses a number too long for an int instead of throwing', () {
      expect(parseCustomFieldNumber('123456789012345678901234'), isNull);
    });
  });

  test('customFieldNumberText uses the decimal separator of the locale', () {
    expect(customFieldNumberText(2.5, 'en'), '2.5');
    expect(customFieldNumberText(2.5, 'de'), '2,5');
    expect(customFieldNumberText(12, 'de'), '12');
  });

  test('parseCustomFieldAmount reads amounts as Paperless stores them', () {
    expect(parseCustomFieldAmount('EUR12.50'), (currency: 'EUR', amount: 12.5));
    expect(parseCustomFieldAmount('usd-3'), (currency: 'USD', amount: -3.0));
    expect(parseCustomFieldAmount('12.50'), (currency: null, amount: 12.5));
    expect(parseCustomFieldAmount(7), (currency: null, amount: 7.0));
    expect(parseCustomFieldAmount('twelve'), isNull);
    expect(parseCustomFieldAmount(null), isNull);
  });
}
