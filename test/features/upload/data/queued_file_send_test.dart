import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/data/queued_file_send.dart';
import 'package:paperless_ai/features/upload/data/upload_item.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

import '../../../support/fake_watched_folder_store.dart';

const _origin = UploadOrigin(
  folderId: 'folder',
  folderName: 'Scans',
  sha256: 'abc',
);

UploadItem _item({
  UploadOrigin? origin = _origin,
  int failedRuns = 0,
  UploadLibrary? library,
}) => UploadItem(
  id: 'a',
  fileName: 'Letter.pdf',
  createdAt: DateTime(2026),
  origin: origin,
  failedRuns: failedRuns,
  library: library,
  phase: WaitingPhase(
    UploadRequest(
      file: UploadFile.fromBytes(Uint8List(1), name: 'Letter.pdf'),
      idempotencyKey: 'key',
      stagedPath: 'staged',
    ),
  ),
);

/// Answers every upload with [answer]: a result, or an exception to throw.
class _Repository implements UploadRepository {
  _Repository(this.answer);

  final Object answer;
  int uploads = 0;

  @override
  Future<UploadResult> upload(
    UploadFile file, {
    required String idempotencyKey,
    bool afterLostAnswer = false,
    List<UploadTag> tags = const [],
    int? libraryId,
    InstanceCancelToken? cancelToken,
    void Function(double sent)? onProgress,
  }) async {
    uploads++;
    if (answer case final Exception error) throw error;
    return answer as UploadResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Logs each step it is asked to take, in order.
class _Send extends QueuedFileSend {
  _Send(
    super.item,
    Object answer, {
    this.countsFailedRuns = false,
    this.startedKept = true,
    this.endedKept = true,
    this.abandonedOnceSent = false,
    super.cancelToken,
  }) : super(
         repository: _Repository(answer),
         folders: FakeWatchedFolderStore(),
         capabilities: null,
       );

  final bool startedKept;
  final bool endedKept;
  final bool abandonedOnceSent;
  final steps = <String>[];

  int get uploads => (repository as _Repository).uploads;

  @override
  final bool countsFailedRuns;

  @override
  bool get canTrack => false;

  @override
  bool get abandoned => abandonedOnceSent && uploads > 0;

  @override
  void onProgress(double share) {}

  @override
  bool saveStarted(UploadItem sending) {
    steps.add('save ${sending.stage.name}');
    return startedKept;
  }

  @override
  bool saveEnded(UploadItem done) {
    steps.add('save ${done.stage.name}');
    return endedKept;
  }

  @override
  void deleteStaged(String path) => steps.add('delete $path');

  @override
  void recordUploaded(String sha256) => steps.add('record $sha256');

  @override
  void noteLibrary(
    UploadOrigin origin,
    UploadLibrary library, {
    required bool available,
  }) => steps.add('library ${library.name} $available');
}

void main() {
  test('a stored file is saved, its staged copy deleted and its hash '
      'recorded', () async {
    final send = _Send(
      _item(
        failedRuns: 2,
        library: const UploadLibrary(id: 2, name: 'Company'),
      ),
      const UploadStored(7),
      countsFailedRuns: true,
    );

    final done = await send.run();

    expect(send.steps, [
      'save sending',
      'save stored',
      'delete staged',
      'record abc',
      'library Company true',
    ]);
    expect(done!.failedRuns, 0);
  });

  test('a file the user chose has no hash to record', () async {
    final send = _Send(_item(origin: null), const UploadStored(7));

    await send.run();

    expect(send.steps, ['save sending', 'save stored', 'delete staged']);
  });

  test('a failed file keeps its staged copy and what the failure says about '
      'the attempt', () async {
    final send = _Send(_item(), const TimeoutError());

    final done = await send.run();

    expect(send.steps, ['save sending', 'save failed']);
    final phase = done!.phase as SendFailedPhase;
    expect(phase.afterLostAnswer, isTrue);
    expect(phase.afterServerError, isFalse);
  });

  test('a failure counts as a failed run only where runs are counted, and '
      'only for a file from a Watched Folder', () async {
    Future<int> runsAfter(UploadItem item, {required bool counts}) async =>
        (await _Send(
          item,
          const TimeoutError(),
          countsFailedRuns: counts,
        ).run())!.failedRuns;

    expect(await runsAfter(_item(failedRuns: 1), counts: true), 2);
    expect(await runsAfter(_item(failedRuns: 1), counts: false), 1);
    expect(await runsAfter(_item(origin: null), counts: true), 0);
  });

  test('a file removed before it was sent is not sent', () async {
    final send = _Send(_item(), const UploadStored(7), startedKept: false);

    expect(await send.run(), isNull);
    expect(send.uploads, 0);
    expect(send.steps, ['save sending']);
  });

  test('a file removed while it was sent loses its staged copy even when it '
      'failed', () async {
    final send = _Send(_item(), const TimeoutError(), endedKept: false);

    await send.run();

    expect(send.steps, ['save sending', 'save failed', 'delete staged']);
  });

  test('nothing more happens to a file once abandoned or cancelled', () async {
    final sends = [
      _Send(_item(), const UploadStored(7), abandonedOnceSent: true),
      _Send(_item(), const TimeoutError(), abandonedOnceSent: true),
      _Send(
        _item(),
        const InstanceRequestCancelled(),
        cancelToken: InstanceCancelToken(),
      ),
    ];

    for (final send in sends) {
      expect(await send.run(), isNull);
      expect(send.steps, ['save sending']);
    }
  });
}
