import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_outlined_text_field.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/metadata_repository.dart';

typedef MetadataSaveCallback = Future<void> Function({
  required String name,
  int? libraryId,
  String? colorHex,
  required bool clearColor,
});

/// Opens a compact bottom sheet to create or edit a tag, correspondent or
/// document type. Returns `true` when the entry was saved.
Future<bool> showMetadataEditorSheet(
  BuildContext context, {
  required MetadataKind kind,
  MetadataItem? existing,
  int? defaultLibraryId,
  List<Library> writableLibraries = const [],
  required MetadataSaveCallback onSave,
}) async {
  var saved = false;
  await showCompactAppBottomSheet(
    context,
    builder: (context) => _MetadataEditorSheetBody(
      kind: kind,
      existing: existing,
      defaultLibraryId: defaultLibraryId,
      writableLibraries: writableLibraries,
      onSave:
          ({required name, libraryId, colorHex, required clearColor}) async {
            await onSave(
              name: name,
              libraryId: libraryId,
              colorHex: colorHex,
              clearColor: clearColor,
            );
            saved = true;
          },
    ),
  );
  return saved;
}

class _MetadataEditorSheetBody extends StatefulWidget {
  const _MetadataEditorSheetBody({
    required this.kind,
    this.existing,
    this.defaultLibraryId,
    required this.writableLibraries,
    required this.onSave,
  });

  final MetadataKind kind;
  final MetadataItem? existing;
  final int? defaultLibraryId;
  final List<Library> writableLibraries;
  final MetadataSaveCallback onSave;

  @override
  State<_MetadataEditorSheetBody> createState() =>
      _MetadataEditorSheetBodyState();
}

class _MetadataEditorSheetBodyState extends State<_MetadataEditorSheetBody> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late Color? _selectedColor = widget.existing?.color;
  late int? _selectedLibraryId = _initialLibraryId();
  bool _saving = false;
  String? _errorText;

  int? _initialLibraryId() {
    if (widget.existing != null) return widget.existing!.libraryId;
    if (widget.writableLibraries.isEmpty) return null;
    if (widget.defaultLibraryId != null &&
        widget.writableLibraries.any((l) => l.id == widget.defaultLibraryId)) {
      return widget.defaultLibraryId;
    }
    return widget.writableLibraries.first.id;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty || _saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      final isTag = widget.kind == MetadataKind.tags;
      final hadColor = widget.existing?.color != null;
      final clearColor = isTag && _selectedColor == null && hadColor;
      final colorHex = isTag && _selectedColor != null
          ? colorToHex(_selectedColor!)
          : null;
      await widget.onSave(
        name: trimmed,
        libraryId: widget.existing == null ? _selectedLibraryId : null,
        colorHex: colorHex,
        clearColor: clearColor,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = errorText(l10n, error);
      });
    }
  }

  String _title(AppLocalizations l10n) =>
      switch ((widget.existing == null, widget.kind)) {
        (true, MetadataKind.tags) => l10n.metadataAddTag,
        (true, MetadataKind.correspondents) => l10n.metadataAddCorrespondent,
        (true, MetadataKind.documentTypes) => l10n.metadataAddDocumentType,
        (false, MetadataKind.tags) => l10n.metadataEditTag,
        (false, MetadataKind.correspondents) => l10n.metadataEditCorrespondent,
        (false, MetadataKind.documentTypes) => l10n.metadataEditDocumentType,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isCreate = widget.existing == null;
    final showLibraryPicker = isCreate && widget.writableLibraries.length > 1;
    final presets = <Color>[
      ...AppTagColorTokens.presets,
      if (widget.existing?.color case final existingColor?
          when !AppTagColorTokens.presets.any(
            (c) => colorToHex(c) == colorToHex(existingColor),
          ))
        existingColor,
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacingTokens.lg,
            ),
            child: Semantics(
              header: true,
              child: Text(_title(l10n), style: theme.textTheme.headlineSmall),
            ),
          ),
          const SizedBox(height: AppSpacingTokens.md),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.lg,
            ),
            child: AppOutlinedTextField(
              controller: _nameController,
              label: l10n.metadataNameLabel,
              error: _errorText,
              autofocus: true,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ),
          if (widget.kind == MetadataKind.tags) ...[
            const SizedBox(height: AppSpacingTokens.md),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingTokens.xs,
              ),
              child: AppSectionHeading(l10n.metadataColorHeading),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingTokens.md,
              ),
              child: Wrap(
                spacing: AppSpacingTokens.xs,
                runSpacing: AppSpacingTokens.xs,
                children: [
                  _ColorSwatch(
                    color: null,
                    selected: _selectedColor == null,
                    label: l10n.metadataColorNone,
                    enabled: !_saving,
                    onTap: () => setState(() => _selectedColor = null),
                  ),
                  for (final preset in presets)
                    _ColorSwatch(
                      color: preset,
                      selected:
                          _selectedColor != null &&
                          colorToHex(_selectedColor!) == colorToHex(preset),
                      label: l10n.metadataColorPreset(colorToHex(preset)),
                      enabled: !_saving,
                      onTap: () => setState(() => _selectedColor = preset),
                    ),
                ],
              ),
            ),
          ],
          if (showLibraryPicker) ...[
            const SizedBox(height: AppSpacingTokens.md),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingTokens.xs,
              ),
              child: AppSectionHeading(l10n.metadataLibraryHeading),
            ),
            Padding(
              padding: listPagePadding,
              child: AppSegmentedList(
                children: [
                  AppChoiceListItem<int>(
                    title: l10n.metadataLibraryHeading,
                    tooltip: l10n.metadataLibraryHeading,
                    choices: [for (final l in widget.writableLibraries) l.id],
                    label: (id) => widget.writableLibraries
                        .firstWhere((l) => l.id == id)
                        .name,
                    value: _selectedLibraryId,
                    onSelected: (id) => setState(() => _selectedLibraryId = id),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacingTokens.md),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _nameController,
            builder: (context, value, _) {
              final canSubmit = value.text.trim().isNotEmpty && !_saving;
              return AppBottomActions(
                children: [
                  AppButton(
                    label: isCreate ? l10n.metadataCreate : l10n.metadataSave,
                    onPressed: canSubmit ? _submit : null,
                  ),
                  AppButton(
                    label: l10n.cancel,
                    style: AppButtonStyle.text,
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final Color? color;
  final bool selected;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDarkSwatch =
        color != null &&
        ThemeData.estimateBrightnessForColor(color!) == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AppSpacingTokens.xxl,
            height: AppSpacingTokens.xxl,
            child: Center(
              child: Container(
                width: AppSizeTokens.avatar,
                height: AppSizeTokens.avatar,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color ?? colors.surfaceContainerHighest,
                  border: Border.all(
                    color: selected ? colors.primary : colors.outlineVariant,
                    width: selected
                        ? AppSizeTokens.selectionOutline
                        : AppSizeTokens.hairline,
                  ),
                ),
                child: color == null
                    ? Icon(
                        Icons.format_color_reset_outlined,
                        size: AppSizeTokens.iconSmall,
                        color: colors.onSurfaceVariant,
                      )
                    : selected
                    ? Icon(
                        Icons.check,
                        size: AppSizeTokens.iconSmall,
                        color: isDarkSwatch
                            ? AppTagColorTokens.lightForeground
                            : AppTagColorTokens.darkForeground,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
