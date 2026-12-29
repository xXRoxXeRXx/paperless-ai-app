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
  group('Storing a new version of a file', () {
    test('is offered in the Built-in Archive, not in Companion Mode', () {
      expect(_paperlessAi(version: '4.8.0').canStoreVersion(), isTrue);
      expect(
        _paperlessAi(mode: ArchiveMode.companion).canStoreVersion(),
        isFalse,
      );
      expect(_paperlessAi(canWrite: false).canStoreVersion(), isFalse);
    });

    test('is offered on Paperless-ngx from 3.0 on', () {
      expect(_ngx(version: '2.20.0').canStoreVersion(), isFalse);
      expect(_ngx(version: '3.0.0').canStoreVersion(), isTrue);
      expect(
        _ngx(version: '3.0.0').canStoreVersion(userCanChange: false),
        isFalse,
      );
    });
  });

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

    test('the original goes to the Trash only when the user may change it', () {
      expect(_ngx().canTrashSplitOriginal(userCanChange: true), isTrue);
      expect(_ngx().canTrashSplitOriginal(userCanChange: false), isFalse);
      expect(_ngx().canTrashSplitOriginal(userCanChange: null), isTrue);
    });

    test('the original goes to the Trash only with the right to delete', () {
      expect(_paperlessAi().canTrashSplitOriginal(userCanChange: null), isTrue);
      expect(
        _paperlessAi(canDelete: false)
            .canTrashSplitOriginal(userCanChange: null),
        isFalse,
      );
      expect(
        _ngx(canDelete: false).canTrashSplitOriginal(userCanChange: null),
        isFalse,
      );
    });
  });

  group('merging', () {
    test('takes a title on Paperless-AI only', () {
      expect(_paperlessAi().mergeTakesTitle, isTrue);
      expect(_ngx().mergeTakesTitle, isFalse);
    });

    const pdf = (libraryId: null, mimeType: _pdf);

    test('Paperless-AI offers Merge in the Built-in Archive of 4.8.2+', () {
      expect(_paperlessAi().canMergeDocuments, isTrue);
      expect(_paperlessAi(version: '4.8.1').canMergeDocuments, isFalse);
      expect(
        _paperlessAi(mode: ArchiveMode.companion).canMergeDocuments,
        isFalse,
      );
      expect(_paperlessAi(canWrite: false).canMergeDocuments, isFalse);
    });

    test('Paperless-ngx offers Merge with the right to add Documents', () {
      expect(_ngx(version: '2.16.0').canMergeDocuments, isTrue);
      expect(_ngx(upload: Access.missingPermission).canMergeDocuments, isFalse);
    });

    test('needs at least two Documents', () {
      expect(_paperlessAi().mergeBlocker(const [pdf]), MergeBlocker.tooFew);
      expect(_ngx().mergeBlocker(const [pdf]), MergeBlocker.tooFew);
      expect(_paperlessAi().mergeBlocker(const [pdf, pdf]), isNull);
      expect(_ngx().mergeBlocker(const [pdf, pdf]), isNull);
    });

    test('takes only PDFs', () {
      const png = (libraryId: null, mimeType: 'image/png');
      expect(
        _paperlessAi().mergeBlocker(const [pdf, png]),
        MergeBlocker.notPdf,
      );
      expect(_ngx().mergeBlocker(const [png, pdf]), MergeBlocker.notPdf);
    });

    test('Paperless-AI needs one Library the user may change', () {
      final caps = _paperlessAi(
        libraries: const [
          Library(id: 1, name: 'Home', role: LibraryRole.editor),
          Library(id: 2, name: 'Work', role: LibraryRole.editor),
          Library(id: 3, name: 'Shared', role: LibraryRole.viewer),
        ],
      );
      expect(
        caps.mergeBlocker(const [
          (libraryId: 1, mimeType: _pdf),
          (libraryId: 1, mimeType: _pdf),
        ]),
        isNull,
      );
      expect(
        caps.mergeBlocker(const [
          (libraryId: 1, mimeType: _pdf),
          (libraryId: 2, mimeType: _pdf),
        ]),
        MergeBlocker.mixedLibraries,
      );
      expect(
        caps.mergeBlocker(const [
          (libraryId: 3, mimeType: _pdf),
          (libraryId: 3, mimeType: _pdf),
        ]),
        MergeBlocker.notAllowed,
      );
    });

    test('Paperless-ngx has no Libraries to mix', () {
      expect(
        _ngx().mergeBlocker(const [
          (libraryId: 1, mimeType: _pdf),
          (libraryId: 2, mimeType: _pdf),
        ]),
        isNull,
      );
    });

    test('without rights Merge is unavailable', () {
      expect(
        _paperlessAi(canWrite: false).mergeBlocker(const [pdf, pdf]),
        MergeBlocker.notAllowed,
      );
      expect(
        _ngx(upload: Access.missingPermission).mergeBlocker(const [pdf, pdf]),
        MergeBlocker.notAllowed,
      );
    });

    test('the originals go to the Trash only when the user may change each '
        'of them', () {
      const yes = (libraryId: null, userCanChange: true);
      const no = (libraryId: null, userCanChange: false);
      const unknown = (libraryId: null, userCanChange: null);
      expect(_ngx().canTrashMergedOriginals(const [yes, unknown]), isTrue);
      expect(_ngx().canTrashMergedOriginals(const [no, yes]), isFalse);
      expect(_ngx().canTrashMergedOriginals(const [yes, no]), isFalse);
    });

    test('the originals go to the Trash only with the right to delete', () {
      const originals = [
        (libraryId: null, userCanChange: null),
        (libraryId: null, userCanChange: null),
      ];
      expect(_paperlessAi().canTrashMergedOriginals(originals), isTrue);
      expect(_ngx().canTrashMergedOriginals(originals), isTrue);
      expect(
        _paperlessAi(canDelete: false).canTrashMergedOriginals(originals),
        isFalse,
      );
      expect(
        _ngx(canDelete: false).canTrashMergedOriginals(originals),
        isFalse,
      );
    });
  });
}
