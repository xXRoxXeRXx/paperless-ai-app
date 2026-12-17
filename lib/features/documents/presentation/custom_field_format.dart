import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

import '../data/document_metadata.dart';

/// The icon of a Custom Field of [dataType], as its rows show it.
IconData customFieldIcon(String? dataType) => switch (dataType) {
  'string' => Icons.short_text,
  'longtext' => Icons.notes,
  'integer' || 'float' => Icons.numbers,
  'monetary' => Icons.payments_outlined,
  'boolean' => Icons.check_box_outlined,
  'date' => Icons.event_outlined,
  'url' => Icons.link,
  'select' => Icons.arrow_drop_down_circle_outlined,
  'documentlink' => Icons.description_outlined,
  _ => Icons.tune,
};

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
    'select' => field!.optionLabel(value),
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
  final parsed = parseCustomFieldAmount(value);
  if (parsed == null) return null;
  final currency = parsed.currency ?? defaultCurrency;
  final format = currency == null
      ? NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 2)
      : NumberFormat.simpleCurrency(locale: locale, name: currency);
  return format.format(parsed.amount);
}

/// The amount and currency of a `monetary` value as Paperless stores it:
/// `EUR12.50`, `12.50` or a number. Null when [value] is none of them.
({String? currency, double amount})? parseCustomFieldAmount(Object? value) {
  if (value is num) return (currency: null, amount: value.toDouble());
  final match = RegExp(r'^([A-Za-z]{3})?(-?\d+(?:\.\d+)?)$')
      .firstMatch('${value ?? ''}'.trim());
  if (match == null) return null;
  return (
    currency: match.group(1)?.toUpperCase(),
    amount: double.parse(match.group(2)!),
  );
}

String? _date(Object value, String locale) {
  final date = DateTime.tryParse('$value');
  return date == null ? null : DateFormat.yMMMd(locale).format(date);
}
