import 'dart:io';

import 'package:flutter/services.dart';

const _backupChannel = MethodChannel('paperless_ai/backup');

/// Keeps [directory] and its contents out of iCloud and iTunes backups on
/// iOS (see ios/Runner/AppDelegate.swift). Android needs nothing: the app
/// turns backup off in its manifest.
Future<void> excludeDirectoryFromBackup(Directory directory) async {
  if (!Platform.isIOS) return;
  await _backupChannel.invokeMethod<void>('excludeFromBackup', directory.path);
}
