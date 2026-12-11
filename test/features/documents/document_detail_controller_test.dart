import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/print/print_service.dart';
import 'package:paperless_ai/core/share/share_service.dart';
import 'package:paperless_ai/features/documents/data/document_detail.dart';
import 'package:paperless_ai/features/documents/data/document_file.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:pdf/pdf.dart';

import '../../support/fake_app_log_store.dart';
import '../../support/fake_print_service.dart';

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

  group('DocumentDetailController.print', () {
    /// A container whose Document 42 has [file] and [detail], printed
    /// through [printer].
    Future<ProviderContainer> printContainer(
      PrintService printer, {
      DocumentFile? file,
      DocumentDetail detail = sampleDetail,
      FakeAppLogStore? logs,
    }) async {
      final container = ProviderContainer(
        overrides: [
          printServiceProvider.overrideWithValue(printer),
          appLogStoreProvider.overrideWithValue(logs ?? FakeAppLogStore()),
          shareServiceProvider.overrideWithValue(_FakeShareService()),
          documentFileProvider(42)
              .overrideWith((ref) async => file ?? sampleFile),
          documentDetailProvider(42).overrideWith((ref) async => detail),
        ],
      );
      addTearDown(container.dispose);
      await container.read(documentFileProvider(42).future);
      await container.read(documentDetailProvider(42).future);
      final sub = container.listen(
        documentDetailControllerProvider(42),
        (_, _) {},
      );
      addTearDown(sub.close);
      return container;
    }

    Future<PrintOutcome> runPrint(ProviderContainer container) => container
        .read(documentDetailControllerProvider(42).notifier)
        .print(fallbackName: 'Document-42');

    test('a PDF goes to the print dialog as it is, named after the title, '
        'and completes', () async {
      final printer = FakePrintService();
      final container = await printContainer(printer);

      expect(await runPrint(container), PrintOutcome.completed);

      final job = printer.jobs.single;
      expect(job.name, 'Invoice');
      expect(await job.layout(PdfPageFormat.a4), sampleFile.bytes);
      expect(container.read(documentDetailControllerProvider(42)), isFalse);
    });

    test('a cancelled print dialog is cancelled', () async {
      final printer = FakePrintService()..confirmPrint = false;
      final container = await printContainer(printer);

      expect(await runPrint(container), PrintOutcome.cancelled);
    });

    test('a print dialog that fails is failed, and logged', () async {
      final printer = FakePrintService()..failure = Exception('no printer');
      final logs = FakeAppLogStore();
      final container = await printContainer(printer, logs: logs);

      expect(await runPrint(container), PrintOutcome.failed);
      expect(container.read(documentDetailControllerProvider(42)), isFalse);
      await Future<void>.delayed(Duration.zero);
      final entry = logs.entries.single;
      expect(entry.level, AppLogLevel.warning);
      expect(entry.tag, 'print');
      expect(entry.message, contains('application/pdf'));
    });

    test('frees the other actions once the PDF is built, while the dialog '
        'is still open', () async {
      final printer = _OpenDialogPrintService();
      final container = await printContainer(printer);
      bool busy() => container.read(documentDetailControllerProvider(42));

      final printing = runPrint(container);
      expect(busy(), isTrue);
      await printer.laidOut.future;
      expect(busy(), isFalse);

      expect(
        await container
            .read(documentDetailControllerProvider(42).notifier)
            .download(fallbackName: 'Document-42'),
        DownloadOutcome.saved,
      );
      printer.close.complete(false);
      expect(await printing, PrintOutcome.cancelled);
      expect(busy(), isFalse);
    });

    test('an image is printed as a PDF', () async {
      final printer = FakePrintService();
      final container = await printContainer(
        printer,
        file: DocumentFile(
          bytes: img.encodePng(img.Image(width: 4, height: 4)),
          mimeType: 'image/png',
        ),
      );

      expect(await runPrint(container), PrintOutcome.completed);

      final pdf = await printer.jobs.single.layout(PdfPageFormat.letter);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });

    test(
      'an image whose header cannot be read fails before the dialog opens',
      () async {
        final printer = FakePrintService();
        final container = await printContainer(
          printer,
          file: DocumentFile(
            bytes: Uint8List.fromList([1, 2, 3]),
            mimeType: 'image/tiff',
          ),
        );

        expect(await runPrint(container), PrintOutcome.failed);
        expect(printer.jobs, isEmpty);
      },
    );

    test('a file type that cannot be printed is unavailable', () async {
      final printer = FakePrintService();
      final container = await printContainer(
        printer,
        file: DocumentFile(
          bytes: Uint8List.fromList([1, 2, 3]),
          mimeType: 'application/octet-stream',
        ),
      );

      expect(await runPrint(container), PrintOutcome.unavailable);
      expect(printer.jobs, isEmpty);
    });

    test('without a title the job gets the fallback name', () async {
      final printer = FakePrintService();
      final container = await printContainer(
        printer,
        detail: const DocumentDetail(id: 42, title: '  '),
      );

      await runPrint(container);

      expect(printer.jobs.single.name, 'Document-42');
    });
  });
}

/// A print dialog that builds the PDF at once, like the system does when
/// it opens, and stays open until [close] completes.
class _OpenDialogPrintService implements PrintService {
  final laidOut = Completer<void>();
  final close = Completer<bool>();

  @override
  Future<bool> printPdf({
    required String name,
    required PrintLayout layout,
  }) async {
    await layout(PdfPageFormat.a4);
    laidOut.complete();
    return close.future;
  }
}
