import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/now.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/scan/camera_permission.dart';
import '../../../core/scan/document_scanner.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/presentation/upload_entry.dart';

/// True while a scan runs, from the camera explanation to the scanner
/// closing.
class ScanInProgress extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;

  void finish() => state = false;
}

/// Whether a scan runs now, app-wide.
final scanInProgressProvider = NotifierProvider<ScanInProgress, bool>(
  ScanInProgress.new,
);

/// Scans paper with the system document scanner and hands the resulting PDF
/// to the upload form. Nothing happens when the user cancels or the camera
/// may not be used, nor while another scan runs.
Future<void> startScan(BuildContext context, WidgetRef ref) async {
  if (ref.read(scanInProgressProvider)) return;
  final scan = ref.read(scanInProgressProvider.notifier)..start();
  final Uint8List? pdf;
  try {
    pdf = await _captureScan(context, ref);
  } finally {
    scan.finish();
  }
  if (pdf == null || !context.mounted) return;
  final stamp = DateFormat('yyyy-MM-dd HHmm').format(ref.read(nowProvider)());
  final name = AppLocalizations.of(context).scanFileName(stamp);
  final file = UploadFile.fromBytes(pdf, name: '$name.pdf');
  unawaited(ref.read(uploadEntryProvider).enqueue([file]));
}

/// Opens the scanner and returns the captured PDF; `null` when the user
/// cancelled, the camera may not be used or the device has none.
///
/// A device without a camera the scanner can use is told so first, before
/// anything asks for the camera. Before the system asks for the camera the
/// first time, the app explains why it needs it. When access is denied, it
/// offers the system settings.
Future<Uint8List?> _captureScan(BuildContext context, WidgetRef ref) async {
  // Read before any await: the widget behind [ref] may be gone after it.
  final permission = ref.read(cameraPermissionProvider);
  final scanner = ref.read(documentScannerProvider);
  final logger = ref.read(appLoggerProvider);
  if (!await scanner.isAvailable()) {
    if (context.mounted) _noCamera(context);
    return null;
  }
  var access = await permission.status();
  if (access == CameraAccess.notAsked) {
    if (!context.mounted || !await _explainCamera(context)) return null;
    access = await permission.request();
  }
  if (access == CameraAccess.denied) {
    if (context.mounted) await _cameraDenied(context, permission);
    return null;
  }
  try {
    return await scanner.scan();
  } on CameraAccessDenied {
    if (context.mounted) await _cameraDenied(context, permission);
  } on ScannerUnavailable {
    if (context.mounted) _noCamera(context);
  } on Exception catch (error, stackTrace) {
    unawaited(
      logger.error(
        'scan',
        'Document scanner failed',
        detail: _formatScanError(error, stackTrace),
      ),
    );
    if (context.mounted) {
      showAppSnackBar(
        ScaffoldMessenger.of(context),
        AppLocalizations.of(context).scanFailed,
      );
    }
  }
  return null;
}

String _formatScanError(Exception error, StackTrace stackTrace) {
  if (error is DocumentScanException) return error.diagnostics;
  return '${error.runtimeType}: $error\n$stackTrace';
}

/// Says that this device has no camera the scanner can use.
void _noCamera(BuildContext context) {
  showAppSnackBar(
    ScaffoldMessenger.of(context),
    AppLocalizations.of(context).scanNoCamera,
  );
}

/// Says why the camera is needed; true when the user wants to go on.
Future<bool> _explainCamera(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final go = await showAppConfirmDialog(
    context,
    icon: Icons.photo_camera_outlined,
    title: l10n.cameraExplainTitle,
    body: l10n.cameraExplainBody,
    confirmLabel: l10n.cameraExplainContinue,
  );
  return go;
}

/// Explains that the camera is off and offers the system settings.
Future<void> _cameraDenied(
  BuildContext context,
  CameraPermission permission,
) async {
  final l10n = AppLocalizations.of(context);
  final openSettings = await showAppConfirmDialog(
    context,
    icon: Icons.no_photography_outlined,
    title: l10n.cameraDeniedTitle,
    body: l10n.cameraDeniedBody,
    confirmLabel: l10n.cameraOpenSettings,
  );
  if (openSettings) await permission.openSettings();
}
