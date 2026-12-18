import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_intake.dart';
import '../../support/sign_in.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

void main() {
  testWidgets('files shared while the app runs start uploading directly and '
      'show a snackbar with a View action', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf'), fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(find.text('Uploading 2 files…'), findsOneWidget);
    expect(instance.uploads.map((u) => u.fileName), [
      'Letter.pdf',
      'Receipt.jpg',
    ]);
    // Stays on Overview until the user taps View.
    expect(addDocumentFab, findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Receipt.jpg'), findsOneWidget);
  });

  testWidgets(
    'files shared to a closed app upload immediately when it starts',
    (tester) async {
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: FakeShareIntake(
          initial: [fakeUploadFile('Letter.pdf'), fakeUploadFile('Scan.png')],
        ),
      );

      expect(instance.uploads.map((u) => u.fileName), [
        'Letter.pdf',
        'Scan.png',
      ]);
      expect(addDocumentFab, findsOneWidget);
    },
  );

  testWidgets('files shared before the app is connected wait until it is', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
    );
    expect(find.text('Connect to an Instance'), findsOneWidget);

    await signInFromStart(tester);

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('files shared after signing out upload once signed in again', (
    tester,
  ) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );
    await signOutFromAccounts(tester);

    intake.share([fakeUploadFile('Letter.pdf')]);
    await tester.pumpAndSettle();
    expect(instance.uploads, isEmpty);
    await signInFromStart(tester);

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('a share without the upload Capability uploads nothing and '
      'says why', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      scopes: {'read', 'write', 'delete', 'metadata', 'chat'},
    );
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf')]);
    await tester.pumpAndSettle();

    expect(instance.uploads, isEmpty);
    expect(find.text('Uploading 1 file…'), findsNothing);
    expect(
      find.text(
        'The shared files were not uploaded. Your API Key lacks the upload '
        'permission.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('files shared while Capabilities are detected wait, then '
      'upload once upload is allowed', (tester) async {
    final detection = Completer<void>();
    final instance = FakeInstance()
      ..holdRequest = (request) =>
          request.method == 'GET' && request.uri.path == '/api/libraries'
          ? detection.future
          : null;
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
      settle: false,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(instance.uploads, isEmpty);

    detection.complete();
    await tester.pumpAndSettle();

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('a second share appends to the upload queue', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(instance.uploads.map((u) => u.fileName), [
      'Letter.pdf',
      'Receipt.jpg',
    ]);
  });

  testWidgets('a mixed share uploads every file of a type the app takes, '
      'with its MIME type', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([
      fakeUploadFile('Letter.pdf'),
      fakeUploadFile('Invoice.docx'),
      fakeUploadFile('Statement.csv'),
      fakeUploadFile('Order.eml'),
      fakeUploadFile('Movie.mp4'),
    ]);
    await tester.pumpAndSettle();
    expect(
      {for (final u in instance.uploads) u.fileName: u.contentType},
      {
        'Letter.pdf': 'application/pdf',
        'Invoice.docx':
            'application/vnd.openxmlformats-officedocument.'
            'wordprocessingml.document',
        'Statement.csv': 'text/csv',
        'Order.eml': 'message/rfc822',
      },
    );
  });

  testWidgets(
    'a share with no file the app takes leaves the app where it is and '
    'says why',
    (tester) async {
      final instance = FakeInstance();
      final intake = FakeShareIntake();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: intake,
      );

      intake.share([fakeUploadFile('Movie.mp4')]);
      await tester.pumpAndSettle();
      expect(instance.uploads, isEmpty);
      expect(addDocumentFab, findsOneWidget);
      expect(
        find.text(
          'Nothing to upload: only PDFs, images, Office documents, text files '
          'and e-mails can be added.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a share with one missing and one valid file enqueues the valid '
      'file and reports the skipped one', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('share_intake_test');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final validFile = File('${tempDir.path}${Platform.pathSeparator}Valid.pdf')
      ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
    final missingPath = '${tempDir.path}${Platform.pathSeparator}Missing.pdf';

    final stream = StreamController<List<SharedMediaFile>>.broadcast();
    addTearDown(stream.close);
    final intake = DeviceShareIntake(
      getInitialMedia: () async => const [],
      getMediaStream: () => stream.stream,
      reset: () async {},
    );
    final instance = FakeInstance();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    stream.add([
      SharedMediaFile(path: missingPath, type: SharedMediaType.file),
      SharedMediaFile(path: validFile.path, type: SharedMediaType.file),
    ]);
    for (var i = 0; i < 20 && instance.uploads.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(instance.uploads.map((u) => u.fileName), ['Valid.pdf']);
    expect(
      find.text('1 shared file could not be read and was skipped.'),
      findsOneWidget,
    );
  });

  group('"Open with" on Android', () {
    // The plugin hands out a file opened with the app (ACTION_VIEW) like a
    // share: copied to the cache, typed by the MIME type of the intent.
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('open_with_test');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    SharedMediaFile opened(String name, SharedMediaType type, String mime) {
      final file = File('${tempDir.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
      return SharedMediaFile(path: file.path, type: type, mimeType: mime);
    }

    Future<void> pumpWhile(WidgetTester tester, bool Function() waiting) async {
      for (var i = 0; i < 20 && waiting(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('a PDF opened with the closed app uploads when it starts', (
      tester,
    ) async {
      final instance = FakeInstance();
      final pdf = opened(
        'Invoice.pdf',
        SharedMediaType.file,
        'application/pdf',
      );
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: DeviceShareIntake(
          getInitialMedia: () async => [pdf],
          getMediaStream: () => const Stream.empty(),
          reset: () async {},
        ),
      );
      await pumpWhile(tester, () => instance.uploads.isEmpty);

      expect(instance.uploads.map((u) => u.fileName), ['Invoice.pdf']);
      expect(find.text('Uploading 1 file…'), findsOneWidget);
    });

    testWidgets('an image opened while the app runs uploads in the running '
        'app', (tester) async {
      final stream = StreamController<List<SharedMediaFile>>.broadcast();
      addTearDown(stream.close);
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: DeviceShareIntake(
          getInitialMedia: () async => const [],
          getMediaStream: () => stream.stream,
          reset: () async {},
        ),
      );

      stream.add([opened('Scan.jpg', SharedMediaType.image, 'image/jpeg')]);
      await pumpWhile(tester, () => instance.uploads.isEmpty);

      expect(instance.uploads.map((u) => u.fileName), ['Scan.jpg']);
      expect(addDocumentFab, findsOneWidget);
    });

    testWidgets('a text file arrives as text with its copy\'s path and '
        'uploads; a text snippet does not', (tester) async {
      final stream = StreamController<List<SharedMediaFile>>.broadcast();
      addTearDown(stream.close);
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: DeviceShareIntake(
          getInitialMedia: () async => const [],
          getMediaStream: () => stream.stream,
          reset: () async {},
        ),
      );

      stream.add([
        opened('Statement.csv', SharedMediaType.text, 'text/csv'),
        SharedMediaFile(
          path: 'Call me back',
          type: SharedMediaType.text,
          mimeType: 'text/plain',
        ),
      ]);
      await pumpWhile(tester, () => instance.uploads.isEmpty);

      expect(instance.uploads.map((u) => u.fileName), ['Statement.csv']);
      expect(instance.uploads.single.contentType, 'text/csv');
    });

    testWidgets('a file opened without a MIME type is not taken and shows no '
        'error', (tester) async {
      final stream = StreamController<List<SharedMediaFile>>.broadcast();
      addTearDown(stream.close);
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: DeviceShareIntake(
          getInitialMedia: () async => const [],
          getMediaStream: () => stream.stream,
          reset: () async {},
        ),
      );

      // Without a type the plugin passes on the bare URI as a link.
      stream.add([
        SharedMediaFile(
          path: 'content://downloads/public_downloads/42',
          type: SharedMediaType.url,
        ),
      ]);
      await pumpWhile(tester, () => false);

      expect(instance.uploads, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a file opened without the upload Capability uploads nothing '
        'and says why', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'read', 'write', 'delete', 'metadata', 'chat'},
      );
      final pdf = opened(
        'Invoice.pdf',
        SharedMediaType.file,
        'application/pdf',
      );
      const reason =
          'The shared files were not uploaded. Your API Key lacks the upload '
          'permission.';
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: DeviceShareIntake(
          getInitialMedia: () async => [pdf],
          getMediaStream: () => const Stream.empty(),
          reset: () async {},
        ),
      );
      await pumpWhile(tester, () => find.text(reason).evaluate().isEmpty);

      expect(instance.uploads, isEmpty);
      expect(find.text(reason), findsOneWidget);
    });
  });

  testWidgets('a share where every file is unreadable reports how many were '
      'skipped', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share(const [], skipped: 2);
    await tester.pumpAndSettle();

    expect(instance.uploads, isEmpty);
    expect(
      find.text('2 shared files could not be read and were skipped.'),
      findsOneWidget,
    );
  });

  testWidgets('a share stream error is handled without losing later shares', (
    tester,
  ) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.fail(const FileSystemException('share read failed'));
    await tester.pumpAndSettle();
    expect(instance.uploads, isEmpty);

    intake.share([fakeUploadFile('Letter.pdf')]);
    await tester.pumpAndSettle();
    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  group('on Android, only files in the share folder', () {
    // MainActivity copies every shared file into the share folder before
    // the plugin hands it out; any other path did not come from a share.
    late Directory tempDir;
    late Directory shareFolder;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('share_folder_test');
      shareFolder = Directory('${tempDir.path}/shared_intake')..createSync();
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    File write(Directory dir, String name) =>
        File('${dir.path}${Platform.pathSeparator}$name')
          ..createSync(recursive: true)
          ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);

    Future<SharedBatch> receive(List<SharedMediaFile> shared) =>
        DeviceShareIntake(
          getInitialMedia: () async => shared,
          getMediaStream: () => const Stream.empty(),
          reset: () async {},
          sharedFilesRoot: () async => shareFolder.path,
        ).initialFiles();

    test('takes a copy in the share folder', () async {
      final copy = write(Directory('${shareFolder.path}/a1/0'), 'Invoice.pdf');

      final batch = await receive([
        SharedMediaFile(
          path: copy.path,
          type: SharedMediaType.file,
          mimeType: 'application/pdf',
        ),
      ]);

      expect(batch.files.map((f) => f.name), ['Invoice.pdf']);
      expect(batch.skipped, 0);
    });

    test('skips a file of the app outside the share folder', () async {
      final private = write(tempDir, 'chat_history.pdf');

      final batch = await receive([
        SharedMediaFile(
          path: private.path,
          type: SharedMediaType.file,
          mimeType: 'application/pdf',
        ),
        SharedMediaFile(path: private.path, type: SharedMediaType.image),
      ]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 2);
    });

    test(
      'skips a path sent as text that lies outside the share folder',
      () async {
        final private = write(tempDir, 'cache.csv');

        final batch = await receive([
          SharedMediaFile(
            path: private.path,
            type: SharedMediaType.text,
            mimeType: 'text/csv',
          ),
          // A text snippet is no file at all and is not counted.
          SharedMediaFile(path: 'Call me back', type: SharedMediaType.text),
        ]);

        expect(batch.files, isEmpty);
        expect(batch.skipped, 1);
      },
    );

    test('skips a path that climbs out of the share folder', () async {
      write(tempDir, 'secret.pdf');

      final batch = await receive([
        SharedMediaFile(
          path: '${shareFolder.path}/../secret.pdf',
          type: SharedMediaType.file,
        ),
      ]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 1);
    });

    test(
      'skips a link in the share folder that points outside it',
      () async {
        final private = write(tempDir, 'secret.pdf');
        final link = Link('${shareFolder.path}/b2/0/Innocent.pdf')
          ..createSync(private.path, recursive: true);

        final batch = await receive([
          SharedMediaFile(path: link.path, type: SharedMediaType.file),
        ]);

        expect(batch.files, isEmpty);
        expect(batch.skipped, 1);
      },
      // Creating a file link needs extra rights on Windows.
      skip: Platform.isWindows,
    );

    test('reports a copy that could not be made as skipped', () async {
      final batch = await receive([
        SharedMediaFile(
          path: '${shareFolder.path}/c3/0/unreadable',
          type: SharedMediaType.file,
        ),
      ]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 1);
    });
  });

  group('with the App Lock on', () {
    Future<void> unlock(WidgetTester tester) async {
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
    }

    testWidgets('files shared to a closed app wait until the owner unlocks', (
      tester,
    ) async {
      final instance = FakeInstance();
      final authenticator = FakeDeviceAuthenticator(succeeds: false);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
      );

      expect(instance.uploads, isEmpty);
      expect(find.text('Uploading 1 file…'), findsNothing);

      authenticator.succeeds = true;
      await unlock(tester);

      expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
      expect(find.text('Uploading 1 file…'), findsOneWidget);
    });

    testWidgets('files shared while the app is locked wait until the owner '
        'unlocks', (tester) async {
      final instance = FakeInstance();
      final intake = FakeShareIntake();
      final authenticator = FakeDeviceAuthenticator(succeeds: false);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        shareIntake: intake,
      );

      intake.share([fakeUploadFile('Letter.pdf')]);
      await tester.pumpAndSettle();
      expect(instance.uploads, isEmpty);

      authenticator.succeeds = true;
      await unlock(tester);

      expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
    });

    testWidgets('files shared before the lock state is known wait for it', (
      tester,
    ) async {
      final instance = FakeInstance();
      final pending = Completer<UnlockMethod>();
      final authenticator = FakeDeviceAuthenticator()
        ..pendingAvailable = pending;
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
      );

      expect(instance.uploads, isEmpty);

      authenticator.pendingAvailable = null;
      pending.complete(UnlockMethod.biometrics);
      await tester.pumpAndSettle();

      // The start prompt confirmed the owner.
      expect(authenticator.prompts, 1);
      expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
    });
  });
}
