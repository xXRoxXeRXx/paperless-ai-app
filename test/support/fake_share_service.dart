import 'dart:async';
import 'dart:io';

import 'package:paperless_ai/core/share/share_service.dart';

/// Records what the app handed to other apps (device seam).
class FakeShareService implements ShareService {
  /// Files sent to the share sheet, in order.
  final List<SharedFile> shared = [];

  /// Plain texts sent to the share sheet, in order.
  final List<String> sharedTexts = [];

  /// Files opened in another app, in order.
  final List<SharedFile> opened = [];

  /// Files saved via the system "Save as" dialog, in order.
  final List<SharedFile> saved = [];

  /// False simulates a device without an app for the file.
  bool hasAppToOpen = true;

  /// False simulates the user cancelling the "Save as" dialog.
  bool confirmSave = true;

  /// When set, every hand-over throws this.
  Object? failure;

  /// How often [clear] was called.
  int clears = 0;

  /// When set, [clear] waits for it after counting the call.
  Completer<void>? holdClear;

  @override
  Future<void> share(SharedFile file) async {
    if (failure != null) throw failure!;
    shared.add(file);
  }

  @override
  Future<void> shareText(String text) async {
    if (failure != null) throw failure!;
    sharedTexts.add(text);
  }

  @override
  Future<bool> openInOtherApp(SharedFile file) async {
    if (failure != null) throw failure!;
    if (!hasAppToOpen) return false;
    opened.add(file);
    return true;
  }

  @override
  Future<bool> save(SharedFile file) async {
    if (failure != null) throw failure!;
    if (!confirmSave) return false;
    saved.add(file);
    return true;
  }

  @override
  Future<File> createTempFile(String name) async {
    final dir = Directory.systemTemp.createTempSync('fake_share_');
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<bool> saveFile(
    File file, {
    required String name,
    required String mimeType,
  }) async {
    try {
      if (failure != null) throw failure!;
      if (!confirmSave) return false;
      final bytes = file.readAsBytesSync();
      saved.add(SharedFile(bytes: bytes, name: name, mimeType: mimeType));
      return true;
    } finally {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
      try {
        if (file.parent.existsSync()) file.parent.deleteSync();
      } catch (_) {}
    }
  }

  @override
  Future<void> clear() async {
    clears++;
    await holdClear?.future;
  }
}
