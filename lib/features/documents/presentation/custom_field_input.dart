import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/iso_day.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_option_picker_sheet.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_metadata.dart';
import 'custom_field_format.dart';

/// The Custom Field types Edit details offers an input for.
/// `documentlink` and types newer than the app stay read-only.
const editableCustomFieldTypes = {
  'string',
  'longtext',
  'integer',
  'float',
  'monetary',
  'date',
  'boolean',
  'url',
  'select',
};

/// The longest text a `string` Custom Field takes: Paperless-ngx refuses
/// more, Paperless-AI cuts it off.
const customFieldStringMaxLength = 128;

/// The range of an `integer` Custom Field (Paperless-ngx stores 32 bits).
const customFieldIntegerMin = -2147483648;
const customFieldIntegerMax = 2147483647;

/// Asks for a new value of Custom Field [field], whose current value is
/// [current], with the input its type takes: a text sheet, the date
/// picker, or a picker of Yes and No or of the `select` options. Returns the value as [CustomFieldEdit.set] takes it, or
/// null when the user left without one.
Future<Object?> askCustomFieldValue(
  BuildContext context, {
  required CustomFieldDefinition field,
  required Object? current,
  required DateTime now,
}) async {
  switch (field.dataType) {
    case 'date':
      final picked = await showAppDatePicker(
        context,
        now: now,
        initial: DateTime.tryParse('$current'),
        allowFuture: true,
      );
      return picked == null ? null : formatIsoDay(picked);
    case 'select':
      return _pick(context, field, current, {
        for (final option in field.selectOptions) option.label: option.id,
      });
    case 'boolean':
      final l10n = AppLocalizations.of(context);
      return _pick(context, field, current, {
        l10n.detailCustomFieldYes: true,
        l10n.detailCustomFieldNo: false,
      });
    default:
      return showAppBottomSheet<Object>(
        context,
        initialSize: 0.5,
        builder: (context, scroll) => CustomFieldTextSheet(
          field: field,
          current: current,
          scroll: scroll,
        ),
      );
  }
}

/// Picks one of [choices] (label to value) in an [AppOptionPickerSheet];
/// null when the user kept [current] or picked nothing.
Future<Object?> _pick(
  BuildContext context,
  CustomFieldDefinition field,
  Object? current,
  Map<String, Object> choices,
) async {
  final l10n = AppLocalizations.of(context);
  String? picked;
  final currentLabel = choices.entries
      .where((c) => '${c.value}' == '$current')
      .firstOrNull
      ?.key;
  await showAppBottomSheet<void>(
    context,
    builder: (context, scroll) => AppOptionPickerSheet(
      title: field.name,
      searchHint: l10n.editCustomFieldSearchOptions,
      options: choices.keys.toList(),
      selected: {?currentLabel},
      scroll: scroll,
      onChanged: (labels) => picked = labels.firstOrNull,
    ),
  );
  if (picked == null || picked == currentLabel) return null;
  return choices[picked];
}

/// A number the user typed: digits with an optional leading minus and at
/// most one decimal separator, a comma or a dot whatever the locale (no
/// thousands separators, so `1.250` is never read as 1250). Null when it
/// is no such number.
num? parseCustomFieldNumber(String text) {
  final match = RegExp(r'^(-?\d+)(?:[.,](\d+))?$').firstMatch(text.trim());
  if (match == null) return null;
  final decimals = match.group(2);
  // Too many digits for an int is no number the Instance takes either.
  return decimals == null
      ? int.tryParse(match.group(1)!)
      : double.tryParse('${match.group(1)}.$decimals');
}

/// [value] as the text field shows it: without grouping, with the
/// decimal separator of [locale].
String customFieldNumberText(num value, String locale) =>
    '$value'.replaceAll('.', _decimalSeparator(locale));

String _decimalSeparator(String locale) =>
    NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP;

/// The sheet for a Custom Field typed as text: `string`, `longtext`,
/// `url`, `integer`, `float` and `monetary`. Done checks the value and
/// closes the sheet with it, as [CustomFieldEdit.set] takes it.
class CustomFieldTextSheet extends StatefulWidget {
  const CustomFieldTextSheet({
    super.key,
    required this.field,
    required this.current,
    this.scroll,
  });

  final CustomFieldDefinition field;
  final Object? current;
  final ScrollController? scroll;

  @override
  State<CustomFieldTextSheet> createState() => _CustomFieldTextSheetState();
}

class _CustomFieldTextSheetState extends State<CustomFieldTextSheet> {
  TextEditingController? _controller;
  TextEditingController get _text => _controller!;
  String? _error;

  String get _type => widget.field.dataType;

  /// The currency of a `monetary` value: the one it has, else the
  /// field's default; null keeps a plain amount.
  late final String? _currency =
      parseCustomFieldAmount(widget.current)?.currency ??
      widget.field.defaultCurrency?.toUpperCase();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= TextEditingController(text: _initialText());
  }

  String _initialText() {
    final current = widget.current;
    if (current == null) return '';
    final locale = Localizations.localeOf(context).toLanguageTag();
    switch (_type) {
      case 'integer' || 'float':
        final number = current is num ? current : num.tryParse('$current');
        return number == null
            ? '$current'
            : customFieldNumberText(number, locale);
      case 'monetary':
        final amount = parseCustomFieldAmount(current)?.amount;
        return amount == null
            ? '$current'
            : amount
                  .toStringAsFixed(2)
                  .replaceAll('.', _decimalSeparator(locale));
      default:
        return '$current';
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// The typed value as [CustomFieldEdit.set] takes it, or the error to
  /// show.
  (Object?, String?) _read(AppLocalizations l10n) {
    final raw = _text.text;
    final text = raw.trim();
    if (text.isEmpty) return (null, l10n.editCustomFieldRequired);
    switch (_type) {
      case 'integer':
        final number = parseCustomFieldNumber(text);
        if (number is! int ||
            number < customFieldIntegerMin ||
            number > customFieldIntegerMax) {
          return (null, l10n.editCustomFieldInvalidInteger);
        }
        return (number, null);
      case 'float':
        final number = parseCustomFieldNumber(text);
        if (number == null) return (null, l10n.editCustomFieldInvalidNumber);
        return (number.toDouble(), null);
      case 'monetary':
        final number = parseCustomFieldNumber(text);
        final decimals = text.split(RegExp('[.,]')).skip(1).firstOrNull;
        if (number == null || (decimals?.length ?? 0) > 2) {
          return (null, l10n.editCustomFieldInvalidAmount);
        }
        return ('${_currency ?? ''}${number.toStringAsFixed(2)}', null);
      case 'url':
        final uri = Uri.tryParse(text);
        final valid =
            uri != null &&
            uri.hasScheme &&
            uri.host.isNotEmpty &&
            !text.contains(RegExp(r'\s'));
        return valid ? (text, null) : (null, l10n.editCustomFieldInvalidUrl);
      case 'longtext':
        return (raw.trimRight(), null);
      default:
        return (text, null);
    }
  }

  void _done() {
    final l10n = AppLocalizations.of(context);
    final (value, error) = _read(l10n);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final numeric = const {'integer', 'float', 'monetary'}.contains(_type);
    final currency = _currency;
    return AppSheetLayout(
      title: widget.field.name,
      scroll: widget.scroll,
      actions: [
        AppButton(label: l10n.filterDone, icon: Icons.check, onPressed: _done),
      ],
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xs),
          child: AppOutlinedTextField(
            controller: _text,
            label: l10n.editCustomFieldValue,
            helper: _type == 'monetary' && currency != null
                ? l10n.editCustomFieldCurrency(currency)
                : null,
            error: _error,
            autofocus: true,
            keyboardType: switch (_type) {
              'url' => TextInputType.url,
              'longtext' => TextInputType.multiline,
              'integer' => const TextInputType.numberWithOptions(signed: true),
              _ when numeric => const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              _ => TextInputType.text,
            },
            textInputAction: _type == 'longtext'
                ? TextInputAction.newline
                : TextInputAction.done,
            minLines: _type == 'longtext' ? 3 : null,
            maxLines: _type == 'longtext' ? null : 1,
            maxLength: _type == 'string' ? customFieldStringMaxLength : null,
            onSubmitted: _type == 'longtext' ? null : (_) => _done(),
          ),
        ),
      ],
    );
  }
}
