import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_option_picker_sheet.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_detail.dart';
import '../data/document_metadata.dart';
import '../data/document_update.dart';
import 'custom_field_format.dart';
import 'custom_field_input.dart';
import 'document_detail_controller.dart';
import 'document_editor.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';
import 'storage_path_options.dart';

/// Opens the Edit details sheet of Document [documentId]. The names of
/// tags, correspondents and document types are read again first, so the
/// form knows every name the Document carries.
void showDocumentEditSheet(
  BuildContext context,
  WidgetRef ref,
  int documentId,
) {
  ref.invalidate(documentMetadataProvider);
  showAppBottomSheet<void>(
    context,
    builder: (context, scroll) =>
        DocumentEditSheet(documentId: documentId, scroll: scroll),
  );
}

/// The content of the Edit details sheet: the title as a text field, then
/// the created date, correspondent, document type, storage path (where
/// the Document's Library has any), tags and (with Libraries) the Library
/// as rows, the Document's Custom Fields with Add field, and Save at the
/// bottom. Only the fields the user changed are sent; the sheet closes
/// once the Instance saved them.
class DocumentEditSheet extends ConsumerWidget {
  const DocumentEditSheet({super.key, required this.documentId, this.scroll});

  final int documentId;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(documentId));
    final metadata = ref.watch(documentMetadataProvider);
    if (detail.value case final loaded? when !metadata.isLoading) {
      if (metadata.value case final names?) {
        return _DocumentEditForm(
          detail: loaded,
          metadata: names.inLibrary(loaded.libraryId),
          scroll: scroll,
        );
      }
    }
    final error = detail.error ?? metadata.error;
    if (error != null) {
      return AppStateView.error(
        title: l10n.detailLoadFailed,
        message: errorText(l10n, error),
        actionLabel: l10n.tryAgain,
        onAction: () {
          ref.invalidate(documentDetailProvider(documentId));
          ref.invalidate(documentMetadataProvider);
        },
      );
    }
    return const AppStateView.loading();
  }
}

class _DocumentEditForm extends ConsumerStatefulWidget {
  const _DocumentEditForm({
    required this.detail,
    required this.metadata,
    this.scroll,
  });

  final DocumentDetail detail;

  /// The names in the Document's Library.
  final DocumentMetadata metadata;
  final ScrollController? scroll;

  @override
  ConsumerState<_DocumentEditForm> createState() => _DocumentEditFormState();
}

class _DocumentEditFormState extends ConsumerState<_DocumentEditForm> {
  late final _title = TextEditingController(text: widget.detail.title);
  late DateTime? _created = widget.detail.created;
  late String? _correspondent = _initialCorrespondent;
  late String? _documentType = _initialDocumentType;
  late int? _storagePathId = widget.detail.storagePathId;
  late Set<String> _tags = {..._initialTags};
  late int? _libraryId = widget.detail.libraryId;

  /// The Custom Fields the Document will have, in order: its own as read
  /// (less those removed), then those added.
  late List<int> _fieldIds = [
    for (final value in widget.detail.customFields) value.fieldId,
  ];

  /// The Custom Field values as the Document has them now.
  late final Map<int, Object?> _initialValues = {
    for (final value in widget.detail.customFields) value.fieldId: value.value,
  };

  /// The Custom Field values as edited, by field id.
  late final Map<int, Object?> _values = {..._initialValues};
  String? _titleError;
  var _saving = false;

  String? get _initialCorrespondent => switch (widget.detail.correspondentId) {
    final id? => widget.metadata.correspondentName(
      id,
      libraryId: widget.detail.libraryId,
    ),
    null => null,
  };

  String? get _initialDocumentType => switch (widget.detail.documentTypeId) {
    final id? => widget.metadata.documentTypeName(
      id,
      libraryId: widget.detail.libraryId,
    ),
    null => null,
  };

  /// Some tag of the Document has no known name. Its tags cannot be
  /// changed then: they go by name, so the nameless ones would be lost.
  bool get _hasNamelessTags =>
      _initialTags.length != widget.detail.tagIds.length;

  List<String> get _initialTags => [
    for (final id in widget.detail.tagIds)
      ?widget.metadata.tagName(id, libraryId: widget.detail.libraryId),
  ];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  /// The fields the user changed.
  DocumentUpdate _changes() {
    final detail = widget.detail;
    final title = _title.text.trim();
    final initialTags = _initialTags.toSet();
    final created = _created;
    return DocumentUpdate(
      title: title == detail.title ? null : title,
      created: created == null || DateUtils.isSameDay(created, detail.created)
          ? null
          : created,
      correspondent: _correspondent == _initialCorrespondent
          ? null
          : MetadataChange(_correspondent),
      documentType: _documentType == _initialDocumentType
          ? null
          : MetadataChange(_documentType),
      // The picked storage path belongs to the Document's Library; it is
      // not sent along a move to another Library.
      storagePath:
          _storagePathId == detail.storagePathId ||
              _libraryId != detail.libraryId
          ? null
          : StoragePathChange(_storagePathId),
      tags: _tags.length == initialTags.length && _tags.containsAll(initialTags)
          ? null
          : _tags.toList(),
      libraryId: _libraryId == detail.libraryId ? null : _libraryId,
      // Custom Fields belong to the Document's Library, as storage paths.
      customFields: _libraryId != detail.libraryId
          ? null
          : _customFieldChanges(),
    );
  }

  CustomFieldDefinition? _field(int id) =>
      widget.metadata.customField(id, libraryId: widget.detail.libraryId);

  /// One edit per Custom Field the user set, cleared, added or removed.
  List<CustomFieldEdit> _customFieldChanges() => [
    for (final id in _fieldIds)
      if (_field(id) case final field?)
        if (!_initialValues.containsKey(id) ||
            !_sameValue(field, _values[id], _initialValues[id]))
          switch (_values[id]) {
            final Object value => CustomFieldEdit.set(field, value),
            null => CustomFieldEdit.clear(field),
          },
    for (final id in _initialValues.keys)
      if (!_fieldIds.contains(id))
        if (_field(id) case final field?) CustomFieldEdit.remove(field),
  ];

  /// Values read from the Instance and set in the sheet compare equal
  /// when they mean the same: amounts such as `EUR12.5` and `EUR12.50`.
  static bool _sameValue(CustomFieldDefinition field, Object? a, Object? b) {
    if (a == b) return true;
    if (field.dataType != 'monetary') return false;
    final amountA = parseCustomFieldAmount(a);
    final amountB = parseCustomFieldAmount(b);
    return a is String &&
        b is String &&
        amountA != null &&
        amountA.currency == amountB?.currency &&
        amountA.amount == amountB?.amount;
  }

  Future<void> _editCustomField(CustomFieldDefinition field) async {
    final value = await askCustomFieldValue(
      context,
      field: field,
      current: _values[field.id],
      now: ref.read(nowProvider)(),
    );
    if (value == null || !mounted) return;
    setState(() {
      _values[field.id] = value;
      if (!_fieldIds.contains(field.id)) _fieldIds = [..._fieldIds, field.id];
    });
  }

  /// Picks a Custom Field of the Document's Library the Document does not
  /// have yet, then asks for its value; it is added once it has one.
  Future<void> _addCustomField(List<CustomFieldDefinition> fields) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showAppBottomSheet<Set<String>>(
      context,
      builder: (context, scroll) => AppOptionPickerSheet(
        title: l10n.editCustomFieldAdd,
        searchHint: l10n.editCustomFieldSearchFields,
        options: [for (final field in fields) field.name],
        selected: const {},
        startUnpicked: true,
        scroll: scroll,
      ),
    );
    final name = picked?.firstOrNull;
    if (name == null || !mounted) return;
    await _editCustomField(fields.firstWhere((f) => f.name == name));
  }

  void _clearOrRemove(int id, CustomFieldEditKind kind) => setState(() {
    if (kind == CustomFieldEditKind.remove) {
      _fieldIds = [
        for (final other in _fieldIds)
          if (other != id) other,
      ];
      if (!_initialValues.containsKey(id)) _values.remove(id);
    } else {
      _values[id] = null;
    }
  });

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = l10n.editTitleRequired);
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final changes = _changes();
    if (changes.isEmpty) {
      navigator.pop();
      return;
    }
    setState(() {
      _titleError = null;
      _saving = true;
    });
    try {
      final saved = await ref
          .read(documentEditorProvider)
          .update(widget.detail.id, changes);
      if (mounted) navigator.pop();
      if (saved.notes.isEmpty) {
        showAppSnackBar(messenger, l10n.editSaved);
      } else {
        showAppSnackBar(
          messenger,
          l10n.editSavedWithNotes(saved.notes.join(' ')),
          duration: const Duration(seconds: 10),
          showCloseIcon: true,
        );
      }
    } on AccountChanged {
      // The user left the Account.
      if (mounted) setState(() => _saving = false);
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      final rejected = switch (error) {
        CustomFieldRejectedError(:final fieldId) => _field(fieldId)?.name,
        _ => null,
      };
      showAppSnackBar(
        messenger,
        rejected != null
            ? l10n.editCustomFieldRejected(rejected)
            : l10n.editSaveFailed(errorText(l10n, error)),
      );
    }
  }

  Future<void> _pickCreated() async {
    final picked = await showAppDatePicker(
      context,
      now: ref.read(nowProvider)(),
      initial: _created,
    );
    if (picked != null && mounted) setState(() => _created = picked);
  }

  void _pick({
    required String title,
    required String searchHint,
    required List<MetadataItem> items,
    required Set<String> selected,
    required ValueChanged<Set<String>> onChanged,
    bool multiple = false,
  }) {
    final l10n = AppLocalizations.of(context);
    showAppBottomSheet(
      context,
      builder: (context, scroll) => AppOptionPickerSheet(
        title: title,
        searchHint: searchHint,
        options: distinctNames(items),
        selected: selected,
        multiple: multiple,
        noneLabel: l10n.editNone,
        scroll: scroll,
        onChanged: (picked) => setState(() => onChanged(picked)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    final libraryNames = ref.watch(libraryNamesProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final created = _created;
    final libraries = [
      for (final library in caps?.uploadLibraries ?? const <Library>[])
        library.id,
    ];
    final metadata = widget.metadata;
    final storagePaths = storagePathOptions(
      caps,
      metadata,
      libraryId: widget.detail.libraryId,
    );
    final storagePathName = switch (_storagePathId) {
      final id? => metadata.storagePathName(
        id,
        libraryId: widget.detail.libraryId,
      ),
      null => null,
    };

    return AppSheetLayout(
      title: l10n.editDetails,
      scroll: widget.scroll,
      actions: [
        AppButton(
          label: l10n.editSave,
          icon: Icons.check,
          onPressed: _saving ? null : _save,
        ),
      ],
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xs),
          child: AppOutlinedTextField(
            controller: _title,
            label: l10n.detailTitle,
            error: _titleError,
            enabled: !_saving,
            textInputAction: TextInputAction.done,
          ),
        ),
        AppSectionHeading(l10n.detailDetails),
        ...appListSegments([
          AppListItem(
            leading: const AppListLeading.icon(Icons.event_outlined),
            title: l10n.detailCreated,
            subtitle: created == null
                ? '–'
                : DateFormat.yMMMd(locale).format(created),
            enabled: !_saving,
            onTap: _pickCreated,
          ),
          AppListItem(
            leading: const AppListLeading.icon(Icons.person_outline),
            title: l10n.detailCorrespondent,
            subtitle: _correspondent ?? l10n.editNone,
            enabled: !_saving,
            onTap: () => _pick(
              title: l10n.detailCorrespondent,
              searchHint: l10n.filterSearchCorrespondents,
              items: metadata.correspondents,
              selected: {?_correspondent},
              onChanged: (picked) => _correspondent = picked.firstOrNull,
            ),
          ),
          AppListItem(
            leading: const AppListLeading.icon(Icons.category_outlined),
            title: l10n.detailDocumentType,
            subtitle: _documentType ?? l10n.editNone,
            enabled: !_saving,
            onTap: () => _pick(
              title: l10n.detailDocumentType,
              searchHint: l10n.filterSearchDocumentTypes,
              items: metadata.documentTypes,
              selected: {?_documentType},
              onChanged: (picked) => _documentType = picked.firstOrNull,
            ),
          ),
          if (storagePaths.isNotEmpty)
            AppListItem(
              leading: const AppListLeading.icon(Icons.account_tree_outlined),
              title: l10n.detailStoragePath,
              subtitle: storagePathName ?? l10n.editNone,
              enabled: !_saving && _libraryId == widget.detail.libraryId,
              onTap: () => _pick(
                title: l10n.detailStoragePath,
                searchHint: l10n.filterSearchStoragePaths,
                items: storagePaths,
                selected: {?storagePathName},
                onChanged: (picked) =>
                    _storagePathId = switch (picked.firstOrNull) {
                      final name? =>
                        storagePaths.firstWhere((p) => p.name == name).id,
                      null => null,
                    },
              ),
            ),
          AppListItem(
            leading: const AppListLeading.icon(Icons.label_outline),
            title: l10n.detailTags,
            subtitle: _tags.isEmpty ? l10n.editNone : _tags.join(', '),
            enabled: !_saving && !_hasNamelessTags,
            onTap: () => _pick(
              title: l10n.detailTags,
              searchHint: l10n.filterSearchTags,
              items: metadata.tags,
              selected: _tags,
              multiple: true,
              onChanged: (picked) => _tags = picked,
            ),
          ),
          if (_libraryId case final libraryId? when libraries.isNotEmpty)
            AppChoiceListItem<int>(
              leadingIcon: Icons.folder_outlined,
              title: l10n.detailLibrary,
              tooltip: l10n.editLibraryTooltip,
              choices: libraries,
              label: (id) => libraryNames[id] ?? '#$id',
              value: libraryId,
              enabled: !_saving,
              onSelected: (id) => setState(() => _libraryId = id),
            ),
        ]),
        ..._customFieldsGroup(l10n, caps, locale),
      ],
    );
  }

  /// The Custom Fields group: a row per field of the Document, then Add
  /// field while the Library has fields the Document lacks. Disabled while
  /// another Library is picked, as the fields belong to the Library.
  List<Widget> _customFieldsGroup(
    AppLocalizations l10n,
    Capabilities? caps,
    String locale,
  ) {
    final canClear = caps?.canClearCustomFields ?? false;
    final enabled = !_saving && _libraryId == widget.detail.libraryId;
    final addable = [
      for (final field in widget.metadata.customFields)
        if (!_fieldIds.contains(field.id) &&
            editableCustomFieldTypes.contains(field.dataType))
          field,
    ];
    if (_fieldIds.isEmpty && addable.isEmpty) return const [];
    return [
      AppSectionHeading(l10n.editCustomFields),
      ...appListSegments([
        for (final id in _fieldIds)
          _customFieldRow(
            l10n,
            id,
            locale,
            enabled: enabled,
            canClear: canClear,
          ),
        if (addable.isNotEmpty)
          AppListItem(
            leading: const AppListLeading.icon(Icons.add),
            title: l10n.editCustomFieldAdd,
            enabled: enabled,
            onTap: () => _addCustomField(addable),
          ),
      ]),
    ];
  }

  Widget _customFieldRow(
    AppLocalizations l10n,
    int id,
    String locale, {
    required bool enabled,
    required bool canClear,
  }) {
    final field = _field(id);
    final value = _values[id];
    final editable =
        field != null && editableCustomFieldTypes.contains(field.dataType);
    return AppListItem(
      leading: AppListLeading.icon(customFieldIcon(field?.dataType)),
      title: field?.name ?? l10n.detailCustomFieldFallback(id),
      subtitle:
          formatCustomFieldValue(
            field,
            value,
            locale: locale,
            yes: l10n.detailCustomFieldYes,
            no: l10n.detailCustomFieldNo,
          ) ??
          '–',
      enabled: enabled,
      onTap: editable ? () => _editCustomField(field) : null,
      action: canClear && field != null
          ? AppActionMenuButton<CustomFieldEditKind>(
              tooltip: l10n.editCustomFieldActions,
              enabled: enabled,
              options: [
                AppMenuOption(
                  value: CustomFieldEditKind.clear,
                  label: l10n.editCustomFieldClear,
                  icon: Icons.backspace_outlined,
                  enabled: value != null,
                ),
                AppMenuOption(
                  value: CustomFieldEditKind.remove,
                  label: l10n.editCustomFieldRemove,
                  icon: Icons.remove_circle_outline,
                ),
              ],
              onSelected: (kind) => _clearOrRemove(id, kind),
            )
          : null,
    );
  }
}
