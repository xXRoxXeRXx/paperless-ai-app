import '../../l10n/generated/app_localizations.dart';
import '../instance/session_info.dart';
import 'capabilities.dart';

/// Translated name of an [ArchiveMode].
String archiveModeText(AppLocalizations l10n, ArchiveMode mode) =>
    switch (mode) {
      ArchiveMode.builtIn => l10n.archiveModeBuiltIn,
      ArchiveMode.companion => l10n.archiveModeCompanion,
    };

/// Translated name of an [InstanceType].
String instanceTypeText(AppLocalizations l10n, InstanceType type) =>
    switch (type) {
      InstanceType.paperlessAi => l10n.instanceTypePaperlessAi,
      InstanceType.paperlessNgx => l10n.instanceTypePaperlessNgx,
    };

/// Which software the Instance runs, for display: the Instance Type, on
/// Paperless-AI with the [archiveMode] when known ("Paperless-AI · Built-in
/// Archive").
String instanceKindText(
  AppLocalizations l10n,
  InstanceType type, {
  ArchiveMode? archiveMode,
}) => switch ((type, archiveMode)) {
  (InstanceType.paperlessAi, final mode?) => l10n.instanceTypeWithArchiveMode(
    instanceTypeText(l10n, type),
    archiveModeText(l10n, mode),
  ),
  _ => instanceTypeText(l10n, type),
};

/// Status text of a function the Instance Type has no such function for.
/// Only Paperless-ngx lacks functions.
String unsupportedByInstanceTypeText(AppLocalizations l10n) =>
    l10n.capabilityUnsupportedByInstanceType(l10n.instanceTypePaperlessNgx);

/// Why a function with [access] cannot be used, for its entry point; null
/// when it can. [missingPermission] names the scope the function needs, and
/// [disabledOnInstance] explains when the Instance has switched it off.
String? unavailableReasonText(
  AppLocalizations l10n,
  Access access, {
  required String missingPermission,
  String? disabledOnInstance,
}) => switch (access) {
  Access.available => null,
  Access.missingPermission => missingPermission,
  Access.disabledOnInstance =>
    disabledOnInstance ?? l10n.capabilityDisabledOnInstance,
  Access.noWritableLibrary => l10n.accessUploadNoLibrary,
  Access.unsupportedByInstanceType => unsupportedByInstanceTypeText(l10n),
};
