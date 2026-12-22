import 'dart:async';

import 'package:paperless_ai/core/background/background_scheduler.dart';
import 'package:paperless_ai/core/background/device_state.dart';
import 'package:paperless_ai/core/background/queue_change_signal.dart';

/// [QueueChangeSignal] within the test: [notify] reaches [changes] at once.
class FakeQueueChangeSignal implements QueueChangeSignal {
  final _changes = StreamController<String>.broadcast(sync: true);

  /// The Account ids notified, in order.
  final notified = <String>[];

  @override
  void notify(String accountId) {
    notified.add(accountId);
    _changes.add(accountId);
  }

  @override
  Stream<String> get changes => _changes.stream;
}

/// [DeviceState] the test sets.
class FakeDeviceState implements DeviceState {
  FakeDeviceState({
    this.metered = false,
    this.batteryOptimized = false,
    this.name,
  });

  bool metered;

  /// When set, [isMeteredNetwork] answers only once it completes, with
  /// what held when it was asked.
  Completer<void>? holdMetered;
  bool batteryOptimized;

  /// The name the user gave the device; null for none.
  String? name;

  /// How often the battery optimisation settings were opened.
  var settingsOpened = 0;

  @override
  Future<bool> isMeteredNetwork() async {
    final asked = metered;
    await holdMetered?.future;
    return asked;
  }

  @override
  Future<bool> isBatteryOptimized() async => batteryOptimized;

  @override
  Future<bool> openBatteryOptimizationSettings() async {
    settingsOpened++;
    return true;
  }

  @override
  Future<String?> deviceName() async => name;
}

/// [BackgroundScheduler] that records what it was told.
class FakeBackgroundScheduler implements BackgroundScheduler {
  /// Whether the periodic job is registered.
  var scheduled = false;

  /// The periodic job's constraint: an unmetered network only.
  bool? unmeteredOnly;

  /// The constraints of the runs asked for with [runNow], in order.
  final runs = <bool>[];

  @override
  Future<void> schedule({required bool unmeteredOnly}) async {
    scheduled = true;
    this.unmeteredOnly = unmeteredOnly;
  }

  @override
  Future<void> cancel() async {
    scheduled = false;
    unmeteredOnly = null;
  }

  @override
  Future<void> runNow({required bool unmeteredOnly}) async =>
      runs.add(unmeteredOnly);
}
