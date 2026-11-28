import '../../l10n/generated/app_localizations.dart';
import '../instance/session_info.dart';
import 'capabilities.dart';

/// Translated name of an [ArchiveMode].
String archiveModeText(AppLocalizations l10n, ArchiveMode mode) =>
    switch (mode) {
      ArchiveMode.builtIn => l10n.archiveModeBuiltIn,
      ArchiveMode.companion => l10n.archiveModeCompanion,
    };

/// Why a function with [access] cannot be used, for its entry point; null
/// when it can. [missingPermission] names the scope the function needs.
String? unavailableReasonText(
  AppLocalizations l10n,
  Access access, {
  required String missingPermission,
}) => switch (access) {
  Access.available => null,
  Access.missingPermission => missingPermission,
  Access.disabledOnInstance => l10n.accessChatDisabled,
  Access.noWritableLibrary => l10n.accessUploadNoLibrary,
};
