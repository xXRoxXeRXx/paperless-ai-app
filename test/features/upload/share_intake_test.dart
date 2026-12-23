import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/core/widgets/app_snack_bar.dart';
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
    // Its message follows once the first one, with View, had its time.
    await tester.pump(appSnackBarActionTime);
    await tester.pumpAndSettle();
    expect(find.text('Uploading 1 file…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('View'), findsOneWidget);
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
      sharedFilesRoot: () async => tempDir.path,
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

    // The message about the upload waits instead of replacing it.
    expect(find.text('Uploading 1 file…'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      find.text('1 shared file could not be read and was skipped.'),
      findsNothing,
    );
    expect(find.text('Uploading 1 file…'), findsOneWidget);
  });

  group('DeviceShareIntake (receive_sharing_intent, used on iOS)', () {
    // The plugin hands out each file as a path to its copy, typed by the
    // MIME type the sending app gave.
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
          sharedFilesRoot: () async => tempDir.path,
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
          sharedFilesRoot: () async => tempDir.path,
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
          sharedFilesRoot: () async => tempDir.path,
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

    testWidgets('a path outside the App Group container is not read and '
        'counts as skipped', (tester) async {
      final outside = Directory.systemTemp.createTempSync('outside_test');
      addTearDown(() => outside.deleteSync(recursive: true));
      final secret = File('${outside.path}${Platform.pathSeparator}app.log')
        ..writeAsStringSync('private');
      // The same file, reached through `..` from inside the container.
      final escaping = [
        tempDir.path,
        '..',
        outside.path.split(Platform.pathSeparator).last,
        'app.log',
      ].join(Platform.pathSeparator);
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
          sharedFilesRoot: () async => tempDir.path,
        ),
      );

      stream.add([
        SharedMediaFile(
          path: secret.path,
          type: SharedMediaType.text,
          mimeType: 'text/plain',
        ),
        SharedMediaFile(path: escaping, type: SharedMediaType.file),
        opened('Invoice.pdf', SharedMediaType.file, 'application/pdf'),
      ]);
      await pumpWhile(tester, () => instance.uploads.isEmpty);

      expect(instance.uploads.map((u) => u.fileName), ['Invoice.pdf']);
      expect(
        find.text('2 shared files could not be read and were skipped.'),
        findsOneWidget,
      );
    });

    testWidgets('without the App Group container no file is read', (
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
          sharedFilesRoot: () async => null,
        ),
      );
      await pumpWhile(
        tester,
        () => find.textContaining('could not be read').evaluate().isEmpty,
      );

      expect(instance.uploads, isEmpty);
      expect(
        find.text('1 shared file could not be read and was skipped.'),
        findsOneWidget,
      );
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
          sharedFilesRoot: () async => tempDir.path,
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
          sharedFilesRoot: () async => tempDir.path,
        ),
      );
      await pumpWhile(tester, () => find.text(reason).evaluate().isEmpty);

      expect(instance.uploads, isEmpty);
      expect(find.text(reason), findsOneWidget);
    });
  });

  group('DeviceShareIntake copies', () {
    late Directory container;

    setUp(() {
      container = Directory.systemTemp.createTempSync('app_group_test');
    });

    tearDown(() {
      if (container.existsSync()) container.deleteSync(recursive: true);
    });

    File write(String name, [String content = 'content']) =>
        File('${container.path}/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync(content);

    SharedMediaFile shared(File file) =>
        SharedMediaFile(path: file.path, type: SharedMediaType.file);

    /// An intake that looks [later] than the files were written.
    DeviceShareIntake intake({
      List<SharedMediaFile> initial = const [],
      Stream<List<SharedMediaFile>> stream = const Stream.empty(),
      Duration later = Duration.zero,
    }) => DeviceShareIntake(
      getInitialMedia: () async => initial,
      getMediaStream: () => stream,
      reset: () async {},
      sharedFilesRoot: () async => container.path,
      now: () => DateTime.now().add(later),
    );

    List<String> filesLeft() => [
      for (final entry in container.listSync(recursive: true))
        if (entry is File) entry.uri.pathSegments.last,
    ];

    Future<String> read(UploadFile file) async => String.fromCharCodes([
      await for (final chunk in file.openRead()) ...chunk,
    ]);

    test('release deletes the copy of each file, and only that', () async {
      final shares = intake(
        initial: [shared(write('A.pdf')), shared(write('B.pdf'))],
      );
      final batch = await shares.initialFiles();
      expect(batch.files.map((f) => f.name), ['A.pdf', 'B.pdf']);

      await shares.release([batch.files.first, batch.files.first]);

      expect(filesLeft(), ['B.pdf']);
    });

    test('release leaves files it did not hand out alone', () async {
      final other = write('Picked.pdf');

      await intake().release([await UploadFile.fromPath(other.path)]);

      expect(other.existsSync(), true);
    });

    test('a later share of the same name keeps its own copy', () async {
      final stream = StreamController<List<SharedMediaFile>>();
      addTearDown(stream.close);
      final shares = intake(stream: stream.stream);
      final batches = StreamIterator(shares.sharedFiles);
      addTearDown(batches.cancel);

      stream.add([shared(write('Scan.pdf', 'first'))]);
      await batches.moveNext();
      final first = batches.current.files.single;
      stream.add([shared(write('Scan.pdf', 'second'))]);
      await batches.moveNext();
      final second = batches.current.files.single;

      expect(await read(first), 'first');
      await shares.release([first]);
      expect(await read(second), 'second');
    });

    test('a file in a folder of the container is not taken', () async {
      final preferences = write('Library/Preferences/group.plist');

      final batch = await intake(initial: [shared(preferences)]).initialFiles();

      expect(batch.files, isEmpty);
      expect(batch.skipped, 1);
      expect(preferences.existsSync(), true);
    });

    test('the app start deletes copies left over, but not the share that '
        'started it nor what the system keeps there', () async {
      write('Old.pdf');
      write('${DeviceShareIntake.takenFolder}/x/Killed.pdf');
      write('.com.apple.metadata.plist');
      write('Library/Preferences/group.plist');
      final waiting = write('Waiting.pdf', 'waiting');

      final batch = await intake(
        initial: [shared(waiting)],
        later: const Duration(hours: 1),
      ).initialFiles();

      expect(await read(batch.files.single), 'waiting');
      expect(
        filesLeft(),
        unorderedEquals([
          '.com.apple.metadata.plist',
          'group.plist',
          'Waiting.pdf',
        ]),
      );
    });

    test('the app start keeps a copy written just now, which the extension '
        'may still hand over', () async {
      final fresh = write('Fresh.pdf');

      await intake().initialFiles();

      expect(fresh.existsSync(), true);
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

  testWidgets('a skipped file shared while earlier files wait is reported '
      'before their upload', (tester) async {
    final detection = Completer<void>();
    final instance = FakeInstance()
      ..holdRequest = (request) =>
          request.method == 'GET' && request.uri.path == '/api/libraries'
          ? detection.future
          : null;
    final intake = FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
      settle: false,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    intake.share(const [], skipped: 1);
    await tester.pump();
    detection.complete();
    await tester.pumpAndSettle();

    const skipped = '1 shared file could not be read and was skipped.';
    expect(instance.uploads, hasLength(1));
    expect(find.text(skipped), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(skipped), findsNothing);
    expect(find.text('Uploading 1 file…'), findsOneWidget);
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

  group('AndroidShareIntake', () {
    // MainActivity copies every shared file into the share folder and sends
    // each batch over a channel; any other path did not come from a share.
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

    Map<String, Object?> entry(String path, [String? mimeType]) => {
      'path': path,
      'mimeType': mimeType,
    };

    AndroidShareIntake intake(Stream<Object?> events) => AndroidShareIntake(
      events: () => events,
      sharedFilesRoot: () async => shareFolder.path,
    );

    Future<SharedBatch> receive(List<Object?> files, {int skipped = 0}) =>
        intake(Stream.value({'files': files, 'skipped': skipped}))
            .sharedFiles
            .first;

    test('takes a copy in the share folder, typed by its extension or else '
        'by the sending app', () async {
      final pdf = write(Directory('${shareFolder.path}/a1/0'), 'Invoice.pdf');
      final scan = write(Directory('${shareFolder.path}/a1/1'), 'shared');

      final batch = await receive([
        entry(pdf.path, 'application/octet-stream'),
        entry(scan.path, 'image/jpeg'),
      ]);

      expect(batch.files.map((f) => f.name), ['Invoice.pdf', 'shared']);
      expect(batch.files.map((f) => f.mimeType), [
        'application/pdf',
        'image/jpeg',
      ]);
      expect(batch.skipped, 0);
    });

    test('the share that started the app also arrives as a batch', () async {
      expect((await intake(const Stream.empty()).initialFiles()).isEmpty, true);
    });

    test('passes on how many files the native side skipped', () async {
      final batch = await receive(const [], skipped: 2);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 2);
    });

    test('skips a file of the app outside the share folder', () async {
      final private = write(tempDir, 'chat_history.pdf');

      final batch = await receive([entry(private.path)]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 1);
    });

    test('skips a path that climbs out of the share folder', () async {
      write(tempDir, 'secret.pdf');

      final batch = await receive([entry('${shareFolder.path}/../secret.pdf')]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 1);
    });

    test(
      'skips a link in the share folder that points outside it',
      () async {
        final private = write(tempDir, 'secret.pdf');
        final link = Link('${shareFolder.path}/b2/0/Innocent.pdf')
          ..createSync(private.path, recursive: true);

        final batch = await receive([entry(link.path)]);

        expect(batch.files, isEmpty);
        expect(batch.skipped, 1);
      },
      // Creating a file link needs extra rights on Windows.
      skip: Platform.isWindows,
    );

    test('skips a copy that is gone and an entry without a path', () async {
      final batch = await receive([
        entry('${shareFolder.path}/c3/0/Invoice.pdf'),
        {'mimeType': 'application/pdf'},
        'not an entry',
      ]);

      expect(batch.files, isEmpty);
      expect(batch.skipped, 3);
    });

    test(
      'release deletes each copy, and its batch folder once empty',
      () async {
        final first = write(Directory('${shareFolder.path}/e5/0'), 'A.pdf');
        final second = write(Directory('${shareFolder.path}/e5/1'), 'B.pdf');
        final shares = intake(
          Stream.value({
            'files': [entry(first.path), entry(second.path)],
            'skipped': 0,
          }),
        );
        final batch = await shares.sharedFiles.first;

        await shares.release([batch.files.first]);
        expect(first.existsSync(), false);
        expect(second.existsSync(), true);

        await shares.release([batch.files.last, batch.files.last]);
        expect(Directory('${shareFolder.path}/e5').existsSync(), false);
        expect(shareFolder.existsSync(), true);
      },
    );

    test('release leaves files it did not hand out alone', () async {
      final other = write(tempDir, 'Picked.pdf');
      final shares = intake(const Stream.empty());

      await shares.release([await UploadFile.fromPath(other.path)]);

      expect(other.existsSync(), true);
    });

    testWidgets('a file shared to the closed app uploads when it starts', (
      tester,
    ) async {
      final pdf = write(Directory('${shareFolder.path}/d4/0'), 'Invoice.pdf');
      // The native side keeps the batch until the app listens.
      final events = StreamController<Object?>()
        ..add({
          'files': [entry(pdf.path, 'application/pdf')],
          'skipped': 0,
        });
      addTearDown(events.close);
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: intake(events.stream),
      );
      for (var i = 0; i < 20 && instance.uploads.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(instance.uploads.map((u) => u.fileName), ['Invoice.pdf']);
      expect(find.text('Uploading 1 file…'), findsOneWidget);
    });
  });

  group('copies are released', () {
    testWidgets('once the shared files are staged', (tester) async {
      final instance = FakeInstance();
      final intake = FakeShareIntake();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: intake,
      );

      final letter = fakeUploadFile('Letter.pdf');
      intake.share([letter]);
      await tester.pumpAndSettle();

      expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
      expect(intake.released, [letter]);
    });

    testWidgets('right away for a file of a type the app does not upload', (
      tester,
    ) async {
      final intake = FakeShareIntake();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: FakeInstance(),
        store: FakeCredentialStore(_credentials),
        shareIntake: intake,
      );

      final binary = fakeUploadFile('Tool.exe');
      intake.share([binary]);
      await tester.pumpAndSettle();

      expect(intake.released, [binary]);
    });

    testWidgets('when the files are dropped for lack of the upload '
        'Capability', (tester) async {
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

      final letter = fakeUploadFile('Letter.pdf');
      intake.share([letter]);
      await tester.pumpAndSettle();

      expect(instance.uploads, isEmpty);
      expect(intake.released, [letter]);
    });

    testWidgets('not while the files wait behind the App Lock', (tester) async {
      final intake = FakeShareIntake();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: FakeInstance(),
        store: FakeCredentialStore(_credentials),
        authenticator: FakeDeviceAuthenticator(succeeds: false),
        preferences: await lockedPreferences(),
        shareIntake: intake,
      );

      intake.share([fakeUploadFile('Letter.pdf')]);
      await tester.pumpAndSettle();

      expect(intake.released, isEmpty);
    });
  });

  for (final accounts in [1, 2]) {
    testWidgets('signing out drops the files still waiting '
        '($accounts on the device)', (tester) async {
      final instance = FakeInstance();
      final intake = FakeShareIntake();
      final authenticator = FakeDeviceAuthenticator(succeeds: false);
      final store = FakeCredentialStore(_credentials);
      if (accounts == 2) {
        await store.write(
          AccountList(
            accounts: [
              Account(id: 'one', credentials: _credentials),
              Account(id: 'two', credentials: _credentials),
            ],
            activeId: 'one',
          ),
        );
      }
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: store,
        authenticator: authenticator,
        preferences: await lockedPreferences(),
        shareIntake: intake,
      );
      final letter = fakeUploadFile('Letter.pdf');
      intake.share([letter]);
      await tester.pumpAndSettle();
      expect(intake.released, isEmpty);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      unawaited(
        container.read(connectionControllerProvider.notifier).disconnect(),
      );
      await tester.pumpAndSettle();

      expect(intake.released, [letter]);
      authenticator.succeeds = true;
      if (find.text('Unlock').evaluate().isNotEmpty) {
        await tester.tap(find.text('Unlock'));
        await tester.pumpAndSettle();
      }
      expect(instance.uploads, isEmpty);
    });
  }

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
