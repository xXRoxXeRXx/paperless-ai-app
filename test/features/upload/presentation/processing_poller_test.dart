import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/upload/data/upload_item.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';
import 'package:paperless_ai/features/upload/presentation/processing_poller.dart';

import '../../../support/fake_poll_schedule.dart';

UploadItem _item(String id, UploadPhase phase) => UploadItem(
  id: id,
  fileName: '$id.pdf',
  createdAt: DateTime(2026),
  phase: phase,
);

/// Answers each check with [answer], which may throw.
class _Repository implements UploadRepository {
  FutureOr<ProcessingUpdate?> Function(ProcessingTarget target) answer = (_) =>
      null;
  final checked = <ProcessingTarget>[];

  @override
  Future<ProcessingUpdate?> fetchProcessingUpdate(
    ProcessingTarget target,
  ) async {
    checked.add(target);
    return answer(target);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Repository repository;
  late FakePollSchedule schedule;
  late List<UploadItem> items;
  late List<bool> rounds;
  late bool current;
  late ProcessingPoller poller;

  setUp(() {
    repository = _Repository();
    schedule = FakePollSchedule();
    items = [_item('a', const ProcessingPhase(DocumentTarget(1)))];
    rounds = [];
    current = true;
    poller = ProcessingPoller(
      repository: repository,
      schedule: schedule,
      isCurrent: () => current,
      items: () => items,
      update: (id, change) => items = [
        for (final item in items)
          if (item.phase case final ProcessingPhase phase when item.id == id)
            item.withPhase(change(phase))
          else
            item,
      ],
      onChecked: ({required ended}) async => rounds.add(ended),
    );
  });

  test('checks again later while a Document is still processing', () async {
    await poller.check();

    expect(items.single.stage, UploadStage.processing);
    expect(schedule.delays, [ProcessingPoller.interval]);
    expect(rounds, [false]);
  });

  test('stops once processing ended', () async {
    repository.answer = (_) =>
        const ProcessingUpdate(ProcessingStatus.processed);

    await poller.check();

    expect(items.single.stage, UploadStage.processed);
    expect(items.single.storedDocumentId, 1);
    expect(schedule.isScheduled, isFalse);
    expect(rounds, [true]);
  });

  test('takes the Document a task names', () async {
    items = [_item('a', const ProcessingPhase(TaskTarget('task')))];
    repository.answer = (_) =>
        const ProcessingUpdate(ProcessingStatus.processed, documentId: 7);

    await poller.check();

    expect(items.single.storedDocumentId, 7);
  });

  test('checks only the files still processing', () async {
    items = [
      ...items,
      _item('done', const StoredPhase(2)),
      _item(
        'unknown',
        const ProcessingPhase(
          DocumentTarget(3),
          checkFailures: UploadItem.maxCheckFailures,
        ),
      ),
    ];

    await poller.check();

    expect(repository.checked, [const DocumentTarget(1)]);
  });

  test('does nothing without a file still processing', () async {
    items = [_item('done', const StoredPhase(2))];

    await poller.check();
    poller.scheduleNext();

    expect(repository.checked, isEmpty);
    expect(schedule.delays, isEmpty);
    expect(rounds, isEmpty);
  });

  test('waits twice as long after each failed check, then gives up', () async {
    repository.answer = (_) => throw const TimeoutError();

    for (var i = 0; i < UploadItem.maxCheckFailures; i++) {
      await poller.check();
    }

    expect(schedule.delays, [
      ProcessingPoller.interval * 2,
      ProcessingPoller.interval * 4,
    ]);
    expect(items.single.stage, UploadStage.statusUnknown);
    expect(schedule.isScheduled, isFalse);
  });

  test('a Document that is gone is no longer followed', () async {
    repository.answer = (_) => throw const NotFoundError();

    await poller.check();

    expect(items.single.stage, UploadStage.stored);
    expect(schedule.isScheduled, isFalse);
    expect(rounds, [false]);
  });

  test('runs one round of checks at a time', () async {
    final answer = Completer<ProcessingUpdate?>();
    repository.answer = (_) => answer.future;

    final first = poller.check();
    await poller.check();
    poller.scheduleNext();
    expect(repository.checked, hasLength(1));
    expect(schedule.delays, isEmpty);

    answer.complete(null);
    await first;
    expect(schedule.delays, hasLength(1));
  });

  test('drops an answer once the connection is no longer current', () async {
    final answer = Completer<ProcessingUpdate?>();
    repository.answer = (_) => answer.future;

    final check = poller.check();
    current = false;
    answer.complete(const ProcessingUpdate(ProcessingStatus.processed));
    await check;

    expect(items.single.stage, UploadStage.processing);
    expect(schedule.delays, isEmpty);
    expect(rounds, isEmpty);
  });
}
