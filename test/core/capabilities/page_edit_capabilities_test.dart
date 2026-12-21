import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/instance/session_info.dart';

const _pdf = 'application/pdf';

Capabilities _paperlessAi({
  String version = '4.8.2',
  ArchiveMode mode = ArchiveMode.builtIn,
  bool canWrite = true,
  bool canDelete = true,
  List<Library> libraries = const [],
}) => Capabilities(
  archiveMode: mode,
  instanceVersion: version,
  canRead: true,
  canWrite: canWrite,
  canDelete: canDelete,
  archiveChat: Access.available,
  documentChat: Access.available,
  upload: Access.available,
  hasLibraries: libraries.isNotEmpty,
  libraries: libraries,
  uploadLibraries: libraries
      .where((l) => l.role == LibraryRole.editor || l.role == LibraryRole.owner)
      .toList(),
);

Capabilities _ngx({
  String version = '2.18.0',
  bool canWrite = true,
  bool canDelete = true,
  Access upload = Access.available,
}) => Capabilities(
  instanceType: InstanceType.paperlessNgx,
  archiveMode: null,
  instanceVersion: version,
  canRead: true,
  canWrite: canWrite,
  canDelete: canDelete,
  archiveChat: Access.unsupportedByInstanceType,
  documentChat: Access.unsupportedByInstanceType,
  upload: upload,
  hasLibraries: false,
);

void main() {
  group('Edit pages on Paperless-AI', () {
    test('is offered for a PDF in the Built-in Archive of 4.8.2+', () {
      expect(_paperlessAi().canEditPages(mimeType: _pdf), isTrue);
      expect(
        _paperlessAi(version: '4.9.0').canEditPages(mimeType: _pdf),
        isTrue,
      );
    });

    test('is hidden below 4.8.2', () {
      expect(
        _paperlessAi(version: '4.8.1').canEditPages(mimeType: _pdf),
        isFalse,
      );
    });

    test('is hidden in Companion Mode', () {
      expect(
        _paperlessAi(mode: ArchiveMode.companion).canEditPages(mimeType: _pdf),
        isFalse,
      );
    });

    test('takes an Office document with an archived PDF', () {
      const docx =
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      expect(_paperlessAi().canEditPages(mimeType: docx), isFalse);
      expect(
        _paperlessAi().canEditPages(mimeType: docx, hasArchive: true),
        isTrue,
      );
      expect(_paperlessAi().canEditPages(mimeType: 'image/png'), isFalse);
    });

    test('needs the write scope and an editable Library', () {
      expect(
        _paperlessAi(canWrite: false).canEditPages(mimeType: _pdf),
        isFalse,
      );
      final caps = _paperlessAi(
        libraries: const [
          Library(id: 1, name: 'Home', role: LibraryRole.editor),
          Library(id: 2, name: 'Work', role: LibraryRole.viewer),
        ],
      );
      expect(caps.canEditPages(libraryId: 1, mimeType: _pdf), isTrue);
      expect(caps.canEditPages(libraryId: 2, mimeType: _pdf), isFalse);
    });

    test('keeps the original', () {
      expect(_paperlessAi().pageEditReplacesOriginal, isFalse);
    });
  });

  group('Edit pages on Paperless-ngx', () {
    test('is offered for a PDF on 2.18+', () {
      expect(_ngx().canEditPages(mimeType: _pdf), isTrue);
      expect(_ngx(version: '3.0.1').canEditPages(mimeType: _pdf), isTrue);
    });

    test('is hidden on 2.16 and 2.17', () {
      expect(_ngx(version: '2.16.3').canEditPages(mimeType: _pdf), isFalse);
      expect(_ngx(version: '2.17.1').canEditPages(mimeType: _pdf), isFalse);
    });

    test(
      'is hidden for files that are not PDFs, even with an archived PDF',
      () {
        expect(
          _ngx().canEditPages(mimeType: 'image/jpeg', hasArchive: true),
          isFalse,
        );
      },
    );

    test('is hidden without the right to change the Document', () {
      expect(_ngx(canWrite: false).canEditPages(mimeType: _pdf), isFalse);
      expect(
        _ngx().canEditPages(mimeType: _pdf, userCanChange: false),
        isFalse,
      );
    });

    test('replaces the original on 2.x only', () {
      expect(_ngx(version: '2.20.0').pageEditReplacesOriginal, isTrue);
      expect(_ngx(version: '3.0.0').pageEditReplacesOriginal, isFalse);
    });
  });

  group('splitting', () {
    test('Paperless-AI splits wherever pages may be edited', () {
      expect(_paperlessAi().canSplitDocument(mimeType: _pdf), isTrue);
      expect(
        _paperlessAi(version: '4.8.1').canSplitDocument(mimeType: _pdf),
        isFalse,
      );
    });

    test('Paperless-ngx also needs adding Documents', () {
      expect(_ngx().canSplitDocument(mimeType: _pdf), isTrue);
      expect(
        _ngx(upload: Access.missingPermission).canSplitDocument(mimeType: _pdf),
        isFalse,
      );
    });

    test('the original goes to the Trash only with the right to delete', () {
      expect(_paperlessAi().canTrashSplitOriginal(), isTrue);
      expect(_paperlessAi(canDelete: false).canTrashSplitOriginal(), isFalse);
      expect(_ngx(canDelete: false).canTrashSplitOriginal(), isFalse);
    });
  });
}
