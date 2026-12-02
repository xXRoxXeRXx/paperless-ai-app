import 'package:intl/intl.dart';

import '../data/document_metadata.dart';

/// The text a Custom Field [value] shows in [locale], read by its
/// [field] definition; null when there is no value (the row shows a dash).
///
/// Numbers, amounts and dates follow the locale, booleans read [yes] or
/// [no], `select` values show their option's label and `documentlink`
/// values the linked Document ids. Unknown types, values that do not fit
/// their type and a missing [field] fall back to the value as plain text.
String? formatCustomFieldValue(
  CustomFieldDefinition? field,
  Object? value, {
  required String locale,
  required String yes,
  required String no,
}) {
  if (value == null || value == '') return null;
  if (value is List && value.isEmpty) return null;
  final formatted = switch (field?.dataType) {
    'integer' || 'float' => _number(value, NumberFormat.decimalPattern(locale)),
    'monetary' => _monetary(value, field!.defaultCurrency, locale),
    'date' => _date(value, locale),
    'select' => _selectLabel(field!, value),
    'documentlink' => [
      for (final id in value is List ? value : [value]) '#$id',
    ].join(', '),
    _ => null,
  };
  return formatted ?? _plain(value, yes: yes, no: no);
}

String _plain(Object value, {required String yes, required String no}) =>
    switch (value) {
      true => yes,
      false => no,
      List() => value.join(', '),
      _ => '$value',
    };

String? _number(Object value, NumberFormat format) {
  final number = value is num ? value : num.tryParse('$value');
  return number == null ? null : format.format(number);
}

/// `EUR12.50`, `12.50` or a number, as Paperless stores amounts.
String? _monetary(Object value, String? defaultCurrency, String locale) {
  final match = RegExp(r'^([A-Za-z]{3})?(-?\d+(?:\.\d+)?)$')
      .firstMatch('$value'.trim());
  if (match == null) return null;
  final amount = double.parse(match.group(2)!);
  final currency = match.group(1)?.toUpperCase() ?? defaultCurrency;
  final format = currency == null
      ? NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 2)
      : NumberFormat.simpleCurrency(locale: locale, name: currency);
  return format.format(amount);
}

String? _date(Object value, String locale) {
  final date = DateTime.tryParse('$value');
  return date == null ? null : DateFormat.yMMMd(locale).format(date);
}

String? _selectLabel(CustomFieldDefinition field, Object value) {
  for (final option in field.selectOptions) {
    if (option.id == '$value') return option.label;
  }
  return null;
}
