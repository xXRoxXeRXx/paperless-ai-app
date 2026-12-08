import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/metadata_repository.dart';

/// Presentation attributes for one [MetadataKind]: its icon, tonal colour role
/// and localized labels.
class MetadataKindPresentation {
  const MetadataKindPresentation({
    required this.icon,
    required this.tone,
    required this.tabLabel,
    required this.searchHint,
    required this.addLabel,
    required this.editLabel,
    required this.deleteTitle,
    required this.emptyTitle,
  });

  final IconData icon;
  final AppIconTone tone;
  final String tabLabel;
  final String searchHint;
  final String addLabel;
  final String editLabel;
  final String deleteTitle;
  final String emptyTitle;
}

/// Bundles all per-kind UI dispatch for [MetadataKind] in one place.
extension MetadataKindUi on MetadataKind {
  /// Returns the localized labels, icon and tonal role for this kind.
  MetadataKindPresentation ui(AppLocalizations l10n) => switch (this) {
    MetadataKind.tags => MetadataKindPresentation(
      icon: Icons.label_outline,
      tone: AppIconTone.primary,
      tabLabel: l10n.metadataTabTags,
      searchHint: l10n.filterSearchTags,
      addLabel: l10n.metadataAddTag,
      editLabel: l10n.metadataEditTag,
      deleteTitle: l10n.metadataDeleteTagTitle,
      emptyTitle: l10n.metadataEmptyTagsTitle,
    ),
    MetadataKind.correspondents => MetadataKindPresentation(
      icon: Icons.person_outline,
      tone: AppIconTone.secondary,
      tabLabel: l10n.metadataTabCorrespondents,
      searchHint: l10n.filterSearchCorrespondents,
      addLabel: l10n.metadataAddCorrespondent,
      editLabel: l10n.metadataEditCorrespondent,
      deleteTitle: l10n.metadataDeleteCorrespondentTitle,
      emptyTitle: l10n.metadataEmptyCorrespondentsTitle,
    ),
    MetadataKind.documentTypes => MetadataKindPresentation(
      icon: Icons.description_outlined,
      tone: AppIconTone.tertiary,
      tabLabel: l10n.metadataTabDocumentTypes,
      searchHint: l10n.filterSearchDocumentTypes,
      addLabel: l10n.metadataAddDocumentType,
      editLabel: l10n.metadataEditDocumentType,
      deleteTitle: l10n.metadataDeleteDocumentTypeTitle,
      emptyTitle: l10n.metadataEmptyDocumentTypesTitle,
    ),
  };
}
