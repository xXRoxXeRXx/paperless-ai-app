import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells the app's isolate that another one (the background run) changed
/// an Account's upload queue, so the Uploads list shows it at once (device
/// seam). Nothing happens while the app is not running.
abstract interface class QueueChangeSignal {
  /// Says that the upload queue of the Account [accountId] changed.
  void notify(String accountId);

  /// The ids of Accounts whose upload queue another isolate changed.
  Stream<String> get changes;
}

/// [QueueChangeSignal] through a port the app's isolate registers by name;
/// the background run, in the same process, finds it there.
class IsolateQueueChangeSignal implements QueueChangeSignal {
  IsolateQueueChangeSignal();

  static const _portName = 'paperless_ai/upload_queue';

  Stream<String>? _changes;

  @override
  void notify(String accountId) =>
      IsolateNameServer.lookupPortByName(_portName)?.send(accountId);

  @override
  Stream<String> get changes => _changes ??= () {
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(port.sendPort, _portName);
    return port.where((m) => m is String).cast<String>().asBroadcastStream();
  }();
}

/// The app's [QueueChangeSignal]. Tests override it with a fake.
final queueChangeSignalProvider = Provider<QueueChangeSignal>(
  (ref) => IsolateQueueChangeSignal(),
);
