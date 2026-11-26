import 'package:paperless_ai/core/share/share_service.dart';

/// Records what the app handed to other apps (device seam).
class FakeShareService implements ShareService {
  /// Files sent to the share sheet, in order.
  final List<SharedFile> shared = [];

  /// Plain texts sent to the share sheet, in order.
  final List<String> sharedTexts = [];

  /// Files opened in another app, in order.
  final List<SharedFile> opened = [];

  /// False simulates a device without an app for the file.
  bool hasAppToOpen = true;

  /// When set, every hand-over throws this.
  Object? failure;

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
}
