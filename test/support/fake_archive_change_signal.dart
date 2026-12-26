import 'dart:async';

import 'package:paperless_ai/features/documents_provider/data/archive_change_signal.dart';

/// An [ArchiveChangeSignal] within one isolate.
class FakeArchiveChangeSignal implements ArchiveChangeSignal {
  final sent = <ArchiveChange>[];
  final _changes = StreamController<ArchiveChange>.broadcast();

  @override
  void notify(ArchiveChange change) {
    sent.add(change);
    _changes.add(change);
  }

  @override
  Stream<ArchiveChange> get changes => _changes.stream;
}
