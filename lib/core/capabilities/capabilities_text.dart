import '../../l10n/generated/app_localizations.dart';
import '../instance/session_info.dart';
import 'capabilities.dart';

/// Translated name of an [ArchiveMode].
String archiveModeText(AppLocalizations l10n, ArchiveMode mode) =>
    switch (mode) {
      ArchiveMode.builtIn => l10n.archiveModeBuiltIn,
      ArchiveMode.companion => l10n.archiveModeCompanion,
    };

/// Short status of an [Access] for the connection summary.
String accessStatusText(AppLocalizations l10n, Access access) =>
    switch (access) {
      Access.available => l10n.accessAllowed,
      Access.missingPermission => l10n.accessNotAllowed,
      Access.disabledOnInstance => l10n.accessDisabledOnInstance,
      Access.noWritableLibrary => l10n.accessNoWritableLibrary,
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

/// What the API Key may do, for example `Read, Chat, Upload`: the
/// permissions the app uses, as far as the [Capabilities] show them.
String keyPermissionsText(AppLocalizations l10n, Capabilities caps) => [
  if (caps.canRead) l10n.keyPermissionRead,
  if (caps.documentChat != Access.missingPermission) l10n.keyPermissionChat,
  if (caps.upload != Access.missingPermission) l10n.keyPermissionUpload,
].join(', ');

/// Translated name of a [LibraryRole]; null means a non-member admin.
String libraryRoleText(AppLocalizations l10n, LibraryRole? role) =>
    switch (role) {
      LibraryRole.viewer => l10n.libraryRoleViewer,
      LibraryRole.editor => l10n.libraryRoleEditor,
      LibraryRole.owner => l10n.libraryRoleOwner,
      null => l10n.libraryRoleAdmin,
    };
