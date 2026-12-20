import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/features/upload/data/library_upload.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

Capabilities _caps({
  bool hasLibraries = true,
  List<Library> uploadLibraries = const [
    Library(id: 1, name: 'Home', role: LibraryRole.editor),
    Library(id: 2, name: 'Company', role: LibraryRole.editor),
  ],
}) => Capabilities(
  archiveMode: ArchiveMode.builtIn,
  instanceVersion: '4.9.1',
  canRead: true,
  archiveChat: Access.available,
  documentChat: Access.available,
  upload: Access.available,
  hasLibraries: hasLibraries,
  uploadLibraries: hasLibraries ? uploadLibraries : const [],
);

const _company = UploadLibrary(id: 2, name: 'Company');

void main() {
  /// The Library ids sent, in order; each answered by [answer].
  late List<int?> sent;

  Future<UploadResult> Function(int?) sender(
    Object Function(int? libraryId) answer,
  ) => (libraryId) async {
    sent.add(libraryId);
    final result = answer(libraryId);
    if (result is Exception) throw result;
    return result as UploadResult;
  };

  setUp(() => sent = []);

  test('without a chosen Library none is sent', () async {
    final upload = await uploadToLibrary(
      sender((_) => const UploadStored(7)),
      library: null,
      capabilities: _caps(),
    );

    expect(sent, [null]);
    expect(upload.sentToDefault, isFalse);
    expect(upload.result, isA<UploadStored>());
  });

  test('a chosen Library the user may upload to is sent', () async {
    final upload = await uploadToLibrary(
      sender((_) => const UploadStored(7)),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2]);
    expect(upload.sentToDefault, isFalse);
  });

  test(
    'a chosen Library is sent while the Capabilities are not known',
    () async {
      await uploadToLibrary(
        sender((_) => const UploadStored(7)),
        library: _company,
        capabilities: null,
      );

      expect(sent, [2]);
    },
  );

  test('a chosen Library missing from the Capabilities is not sent and the '
      'file goes to the default Library', () async {
    final upload = await uploadToLibrary(
      sender((_) => const UploadStored(7)),
      library: _company,
      capabilities: _caps(
        uploadLibraries: const [
          Library(id: 1, name: 'Home', role: LibraryRole.editor),
        ],
      ),
    );

    expect(sent, [null]);
    expect(upload.sentToDefault, isTrue);
  });

  test('an Instance without Libraries gets none, without a mark', () async {
    final upload = await uploadToLibrary(
      sender((_) => const UploadStored(7)),
      library: _company,
      capabilities: _caps(hasLibraries: false),
    );

    expect(sent, [null]);
    expect(upload.sentToDefault, isFalse);
  });

  test('a 403 for the Library is retried once without it', () async {
    final upload = await uploadToLibrary(
      sender(
        (id) => id == null ? const UploadStored(7) : const ForbiddenError(),
      ),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2, null]);
    expect(upload.sentToDefault, isTrue);
    expect(upload.result, isA<UploadStored>());
  });

  test('a file rejected with the Library is retried once without it', () async {
    final upload = await uploadToLibrary(
      sender(
        (id) => id == null
            ? const UploadStored(7)
            : const UploadRejected('Library not found'),
      ),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2, null]);
    expect(upload.sentToDefault, isTrue);
  });

  test('a file rejected for itself is not sent again', () async {
    final upload = await uploadToLibrary(
      sender((_) => const UploadRejected('Unsupported file type')),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2]);
    expect(upload.sentToDefault, isFalse);
    expect(upload.result, isA<UploadRejected>());
  });

  test('a 404 for the upload is retried once without the Library', () async {
    final upload = await uploadToLibrary(
      sender(
        (id) => id == null ? const UploadStored(7) : const NotFoundError(),
      ),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2, null]);
    expect(upload.sentToDefault, isTrue);
  });

  test('a 400 that names the Library is retried once without it', () async {
    final upload = await uploadToLibrary(
      sender(
        (id) => id == null
            ? const UploadStored(7)
            : const BadRequestError(statusCode: 400, message: 'No library 7'),
      ),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2, null]);
    expect(upload.sentToDefault, isTrue);
  });

  test('any other 400 is not retried', () async {
    await expectLater(
      uploadToLibrary(
        sender(
          (_) => const BadRequestError(
            statusCode: 400,
            message: 'Send the files as multipart/form-data',
          ),
        ),
        library: _company,
        capabilities: _caps(),
      ),
      throwsA(isA<BadRequestError>()),
    );
    expect(sent, [2]);
  });

  test('a duplicate after the retry went nowhere new: no mark', () async {
    final upload = await uploadToLibrary(
      sender(
        (id) => id == null ? const UploadDuplicate(5) : const ForbiddenError(),
      ),
      library: _company,
      capabilities: _caps(),
    );

    expect(sent, [2, null]);
    expect(upload.result, isA<UploadDuplicate>());
    expect(upload.sentToDefault, isFalse);
  });

  test(
    'a duplicate for a Library missing from the Capabilities: no mark',
    () async {
      final upload = await uploadToLibrary(
        sender((_) => const UploadDuplicate(5)),
        library: const UploadLibrary(id: 9, name: 'Old'),
        capabilities: _caps(),
      );

      expect(sent, [null]);
      expect(upload.sentToDefault, isFalse);
    },
  );

  test('a failure of the retry is thrown', () async {
    await expectLater(
      uploadToLibrary(
        sender((_) => const ForbiddenError()),
        library: _company,
        capabilities: _caps(),
      ),
      throwsA(isA<ForbiddenError>()),
    );
    expect(sent, [2, null]);
  });

  test('other failures are not retried', () async {
    await expectLater(
      uploadToLibrary(
        sender((_) => const TimeoutError()),
        library: _company,
        capabilities: _caps(),
      ),
      throwsA(isA<TimeoutError>()),
    );
    expect(sent, [2]);
  });
}
