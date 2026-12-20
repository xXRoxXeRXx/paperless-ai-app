import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/upload/document_picker.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/features/upload/presentation/upload_entry.dart';

import '../../../support/fake_app_log_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

/// A system picker that stays open until the test closes it, or refuses.
class _HeldPicker implements DocumentPicker {
  final _open = <Completer<List<UploadFile>>>[];
  Object? refusal;

  /// How often a picker was asked for.
  int opened = 0;

  void close() => _open.removeAt(0).complete(const []);

  Future<List<UploadFile>> _next() {
    opened++;
    if (refusal != null) return Future.error(refusal!);
    final picker = Completer<List<UploadFile>>();
    _open.add(picker);
    return picker.future;
  }

  @override
  Future<List<UploadFile>> pick() => _next();

  @override
  Future<List<UploadFile>> pickPhotos() => _next();
}

void main() {
  late _HeldPicker picker;
  late FakeAppLogStore logs;
  late UploadEntry entry;

  setUp(() {
    picker = _HeldPicker();
    logs = FakeAppLogStore();
    final container = testContainer(
      instance: FakeInstance(),
      logs: logs,
      overrides: [documentPickerProvider.overrideWithValue(picker)],
    );
    addTearDown(container.dispose);
    entry = container.read(uploadEntryProvider);
  });

  group('UploadEntry', () {
    test('opens no second picker while one is open', () async {
      final first = entry.pickAndUpload();
      await entry.pickAndUpload();
      await entry.pickPhotosAndUpload();

      expect(picker.opened, 1);

      picker.close();
      await first;
      final again = entry.pickAndUpload();
      await pumpEventQueue();
      expect(picker.opened, 2, reason: 'the first one was closed');
      picker.close();
      await again;
    });

    test('logs a picker that refuses instead of throwing', () async {
      picker.refusal = PlatformException(code: 'already_active');

      await entry.pickAndUpload();
      await pumpEventQueue();

      expect(logs.entries, hasLength(1));
      expect(logs.entries.single.level, AppLogLevel.warning);
      expect(logs.entries.single.tag, 'upload');

      // The refusal does not keep the picker closed for good.
      picker.refusal = null;
      final next = entry.pickAndUpload();
      await pumpEventQueue();
      expect(picker.opened, 2);
      picker.close();
      await next;
    });
  });
}
