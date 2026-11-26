import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/scan/camera_permission.dart';
import '../../../core/scan/document_scanner.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'scan_controller.dart';

/// Scans paper and opens the review of the pages. Nothing happens when the
/// user cancels or the camera may not be used.
Future<void> startScan(BuildContext context, WidgetRef ref) async {
  final images = await captureScan(context, ref);
  if (images.isEmpty || !context.mounted) return;
  ref.read(scanControllerProvider.notifier).start(images);
  await context.push(AppRoutes.scan);
}

/// Opens the scanner and returns the captured pages; empty when the user
/// cancelled or the camera may not be used.
///
/// Before the system asks for the camera the first time, the app explains
/// why it needs it. When access is denied, it offers the system settings.
Future<List<Uint8List>> captureScan(
  BuildContext context,
  WidgetRef ref, {
  bool singlePage = false,
}) async {
  final permission = ref.read(cameraPermissionProvider);
  var access = await permission.status();
  if (access == CameraAccess.notAsked) {
    if (!context.mounted || !await _explainCamera(context)) return const [];
    access = await permission.request();
  }
  if (access == CameraAccess.denied) {
    if (context.mounted) await _cameraDenied(context, permission);
    return const [];
  }
  try {
    return await ref.read(documentScannerProvider).scan(singlePage: singlePage);
  } on CameraAccessDenied {
    if (context.mounted) await _cameraDenied(context, permission);
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).scanFailed)),
      );
    }
  }
  return const [];
}

/// Says why the camera is needed; true when the user wants to go on.
Future<bool> _explainCamera(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.photo_camera_outlined),
      title: Text(l10n.cameraExplainTitle),
      content: Text(l10n.cameraExplainBody),
      actions: [
        AppButton(
          label: l10n.cancel,
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: l10n.cameraExplainContinue,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return go ?? false;
}

/// Explains that the camera is off and offers the system settings.
Future<void> _cameraDenied(
  BuildContext context,
  CameraPermission permission,
) async {
  final l10n = AppLocalizations.of(context);
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.no_photography_outlined),
      title: Text(l10n.cameraDeniedTitle),
      content: Text(l10n.cameraDeniedBody),
      actions: [
        AppButton(
          label: l10n.cancel,
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: l10n.cameraOpenSettings,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  if (openSettings ?? false) await permission.openSettings();
}
