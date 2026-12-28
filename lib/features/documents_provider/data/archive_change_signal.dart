import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What another app changed about a Document through the file picker or the
/// iOS Files app, which names them in ArchiveChange.swift. An upload on
/// Android goes through the app's own queue and is not [added].
enum ArchiveChangeKind { added, details, file, deleted }

/// A change to one Document of the Account [accountId].
@immutable
class ArchiveChange {
  const ArchiveChange({
    required this.accountId,
    required this.documentId,
    required this.kind,
  });

  final String accountId;
  final int documentId;
  final ArchiveChangeKind kind;

  @override
  bool operator ==(Object other) =>
      other is ArchiveChange &&
      other.accountId == accountId &&
      other.documentId == documentId &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(accountId, documentId, kind);

  @override
  String toString() => 'ArchiveChange($documentId, ${kind.name})';
}

/// Tells the app's isolate of changes the headless engine behind Android's
/// file picker made, so its views follow (device seam). Nothing happens
/// while the app is not running.
abstract interface class ArchiveChangeSignal {
  void notify(ArchiveChange change);

  Stream<ArchiveChange> get changes;
}

/// [ArchiveChangeSignal] through a port the app's isolate registers by
/// name; both engines run in one process.
class IsolateArchiveChangeSignal implements ArchiveChangeSignal {
  IsolateArchiveChangeSignal();

  static const _portName = 'paperless_ai/archive_changes';

  Stream<ArchiveChange>? _changes;

  @override
  void notify(ArchiveChange change) =>
      IsolateNameServer.lookupPortByName(_portName)
          ?.send([change.accountId, change.documentId, change.kind.name]);

  @override
  Stream<ArchiveChange> get changes => _changes ??= () {
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(port.sendPort, _portName);
    return port
        .expand<ArchiveChange>(
          (message) => switch (message) {
            [final String account, final int document, final String kind] => [
              ArchiveChange(
                accountId: account,
                documentId: document,
                kind: ArchiveChangeKind.values.byName(kind),
              ),
            ],
            _ => const [],
          },
        )
        .asBroadcastStream();
  }();
}

/// The app's [ArchiveChangeSignal]. Tests override it with a fake.
final archiveChangeSignalProvider = Provider<ArchiveChangeSignal>(
  (ref) => IsolateArchiveChangeSignal(),
);
