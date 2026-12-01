import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';

class _FakeShareService implements ShareService {
  Completer<bool>? saveCompleter;
  bool saveResult = true;
  bool openResult = true;
  bool shouldThrow = false;
  SharedFile? lastFile;

  @override
  Future<bool> save(SharedFile file) async {
    lastFile = file;
    if (saveCompleter != null) return saveCompleter!.future;
    if (shouldThrow) throw Exception('disk full');
    return saveResult;
  }

  @override
  Future<void> share(SharedFile file) async {
    lastFile = file;
    if (shouldThrow) throw Exception('share failed');
  }

  @override
  Future<bool> openInOtherApp(SharedFile file) async {
    lastFile = file;
    if (shouldThrow) throw Exception('open failed');
    return openResult;
  }

  @override
  Future<void> shareText(String text) async {}

  @override
  Future<File> createTempFile(String name) =>
      throw UnimplementedError('createTempFile');

  @override
  Future<bool> saveFile(
    File file, {
    required String name,
    required String mimeType,
  }) => throw UnimplementedError('saveFile');

  @override
  Future<void> clear() async {}
}

void main() {
  final sampleFile = DocumentFile(
    bytes: Uint8List.fromList([1, 2, 3]),
    mimeType: 'application/pdf',
  );
  const sampleDetail = DocumentDetail(
    id: 42,
    title: 'Invoice',
    originalFileName: 'invoice.pdf',
  );

  ProviderContainer makeContainer(_FakeShareService share) => ProviderContainer(
    overrides: [
      shareServiceProvider.overrideWithValue(share),
      documentFileProvider(42).overrideWith((ref) async => sampleFile),
      documentDetailProvider(42).overrideWith((ref) async => sampleDetail),
    ],
  );

  group('DocumentDetailController', () {
    test('download sets busy while saving and returns DownloadOutcome.saved', () async {
      final share = _FakeShareService()..saveCompleter = Completer<bool>();
      final container = makeContainer(share);
      addTearDown(container.dispose);

      await container.read(documentFileProvider(42).future);
      await container.read(documentDetailProvider(42).future);
      final sub = container.listen(
        documentDetailControllerProvider(42),
        (_, _) {},
      );
      addTearDown(sub.close);

      expect(container.read(documentDetailControllerProvider(42)), isFalse);
      final future = container
          .read(documentDetailControllerProvider(42).notifier)
          .download(fallbackName: 'Document-42');
      expect(container.read(documentDetailControllerProvider(42)), isTrue);

      // Concurrent call while busy returns unavailable without invoking share.
      expect(
        await container
            .read(documentDetailControllerProvider(42).notifier)
            .share(fallbackName: 'Document-42'),
        HandOverOutcome.unavailable,
      );

      share.saveCompleter!.complete(true);
      expect(await future, DownloadOutcome.saved);
      expect(container.read(documentDetailControllerProvider(42)), isFalse);
      expect(share.lastFile?.name, 'invoice.pdf');
    });

    test('openInOtherApp maps no-app and error outcomes', () async {
      final share = _FakeShareService()..openResult = false;
      final container = makeContainer(share);
      addTearDown(container.dispose);

      await container.read(documentFileProvider(42).future);
      await container.read(documentDetailProvider(42).future);
      final sub = container.listen(
        documentDetailControllerProvider(42),
        (_, _) {},
      );
      addTearDown(sub.close);

      expect(
        await container
            .read(documentDetailControllerProvider(42).notifier)
            .openInOtherApp(fallbackName: 'Document-42'),
        HandOverOutcome.noApp,
      );

      share.shouldThrow = true;
      expect(
        await container
            .read(documentDetailControllerProvider(42).notifier)
            .openInOtherApp(fallbackName: 'Document-42'),
        HandOverOutcome.failed,
      );
      expect(container.read(documentDetailControllerProvider(42)), isFalse);
    });
  });
}
