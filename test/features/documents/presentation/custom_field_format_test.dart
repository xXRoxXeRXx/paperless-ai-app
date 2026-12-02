import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:paperless_ai/features/documents/data/document_metadata.dart';
import 'package:paperless_ai/features/documents/presentation/custom_field_format.dart';

CustomFieldDefinition _field(
  String type, {
  String? currency,
  List<CustomFieldSelectOption> options = const [],
}) => CustomFieldDefinition(
  id: 1,
  name: 'Field',
  dataType: type,
  defaultCurrency: currency,
  selectOptions: options,
);

String? _format(
  CustomFieldDefinition? field,
  Object? value, {
  String locale = 'en',
}) =>
    formatCustomFieldValue(field, value, locale: locale, yes: 'Yes', no: 'No');

void main() {
  setUpAll(() => initializeDateFormatting());

  test('text types show their text; an empty or missing value shows none', () {
    expect(_format(_field('string'), 'ACME-17'), 'ACME-17');
    expect(_format(_field('longtext'), 'Line 1\nLine 2'), 'Line 1\nLine 2');
    expect(
      _format(_field('url'), 'https://example.com/x'),
      'https://example.com/x',
    );
    expect(_format(_field('string'), ''), isNull);
    expect(_format(_field('string'), null), isNull);
  });

  test('numbers follow the locale', () {
    expect(_format(_field('integer'), 12345), '12,345');
    expect(_format(_field('integer'), 12345, locale: 'de'), '12.345');
    expect(_format(_field('float'), 1234.5), '1,234.5');
    expect(_format(_field('float'), 1234.5, locale: 'de'), '1.234,5');
  });

  test('monetary values show their currency, else the default currency', () {
    expect(_format(_field('monetary'), 'EUR1234.50'), '€1,234.50');
    expect(
      _format(_field('monetary'), 'EUR1234.50', locale: 'de'),
      '1.234,50\u00a0€',
    );
    expect(_format(_field('monetary', currency: 'USD'), '12.00'), r'$12.00');
    expect(_format(_field('monetary'), '-3.5'), '-3.50');
    expect(_format(_field('monetary'), 'not money'), 'not money');
  });

  test('booleans read Yes or No', () {
    expect(_format(_field('boolean'), true), 'Yes');
    expect(_format(_field('boolean'), false), 'No');
  });

  test('dates follow the locale', () {
    expect(_format(_field('date'), '2026-10-03'), 'Oct 3, 2026');
    expect(_format(_field('date'), '2026-10-03', locale: 'de'), '3. Okt. 2026');
    expect(_format(_field('date'), 'someday'), 'someday');
  });

  test('select values show the label of their option', () {
    final field = _field(
      'select',
      options: const [
        CustomFieldSelectOption(id: 'a1', label: 'High'),
        CustomFieldSelectOption(id: 'b2', label: 'Low'),
      ],
    );
    expect(_format(field, 'b2'), 'Low');
    expect(_format(field, 'zz'), 'zz');

    final legacy = _field(
      'select',
      options: const [
        CustomFieldSelectOption(id: '0', label: 'Red'),
        CustomFieldSelectOption(id: '1', label: 'Green'),
      ],
    );
    expect(_format(legacy, 1), 'Green');
  });

  test('document links show the linked Document ids', () {
    expect(_format(_field('documentlink'), [3, 9]), '#3, #9');
    expect(_format(_field('documentlink'), <Object?>[]), isNull);
  });

  test('unknown types and missing definitions fall back to plain text', () {
    expect(_format(_field('hologram'), {'a': 1}), '{a: 1}');
    expect(_format(null, 'plain'), 'plain');
    expect(_format(null, 42), '42');
    expect(_format(null, true), 'Yes');
    expect(_format(null, ['x', 'y']), 'x, y');
  });
}
