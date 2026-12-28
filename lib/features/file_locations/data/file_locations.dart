import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/account.dart';
import '../../../core/instance/library.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../documents_provider/data/archive_change_signal.dart';

/// What the Capabilities say about the folders of a location and about
/// changes there.
typedef FileLocationRights = ({
  bool hasLibraries,
  List<Library> libraries,
  bool readsSavedViews,
  bool uploads,
  bool edits,
  bool deletes,
  bool storesVersions,
  List<Library> writableLibraries,

  /// Where uploads go; null for the Instance's default Library.
  int? uploadLibraryId,
});

/// The names of the fixed folders, in the language of the app.
typedef FileLocationTexts = ({
  String allDocuments,
  String libraries,
  String savedViews,
  String correspondents,
  String documentTypes,
  String tags,
  String untitled,
});

/// One Account as a location in the iOS Files app. Read back by
/// `FilesAccount` in ios/ArchiveCore.
class FileLocation {
  const FileLocation({
    required this.account,
    required this.name,
    required this.texts,
    this.rights,
    this.pinnedIds,
  });

  final Account account;

  /// The user and the host of the Instance, below the app's name.
  final String name;
  final FileLocationTexts texts;

  /// Null while the app does not know, which keeps what was last known.
  final FileLocationRights? rights;

  /// The pinned Documents, which the system keeps on the device; null as
  /// for [rights].
  final List<int>? pinnedIds;

  Map<String, Object?> toJson() => {
    'id': account.id,
    'name': name,
    'account': account.toJson(),
    'rights': switch (rights) {
      null => null,
      final rights => {
        'hasLibraries': rights.hasLibraries,
        'libraries': [
          for (final library in rights.libraries)
            {'id': library.id, 'name': library.name},
        ],
        'readsSavedViews': rights.readsSavedViews,
        'uploads': rights.uploads,
        'edits': rights.edits,
        'deletes': rights.deletes,
        'storesVersions': rights.storesVersions,
        'writableLibraries': [
          for (final library in rights.writableLibraries) library.id,
        ],
        'uploadLibrary': rights.uploadLibraryId,
      },
    },
    'pinned': pinnedIds,
    'texts': {
      'allDocuments': texts.allDocuments,
      'libraries': texts.libraries,
      'savedViews': texts.savedViews,
      'correspondents': texts.correspondents,
      'documentTypes': texts.documentTypes,
      'tags': texts.tags,
      'untitled': texts.untitled,
    },
  };
}

/// Every location there is to be. Holds credentials: they go only into the
/// Keychain, and [toString] does not print them.
@immutable
class FileLocationsState {
  FileLocationsState(this.locations) : json = jsonEncode(locations);

  final List<FileLocation> locations;
  final String json;

  @override
  bool operator ==(Object other) =>
      other is FileLocationsState && other.json == json;

  @override
  int get hashCode => json.hashCode;

  @override
  String toString() => 'FileLocationsState(${locations.length})';
}

/// The locations in the iOS Files app (device seam, ADR 0012).
abstract interface class FileLocations {
  /// Whether this device has a Files app the app can offer locations in.
  bool get isSupported;

  /// Makes [state] the locations: the ones not in it go, with their
  /// credentials and the copies the system holds.
  Future<void> publish(FileLocationsState state);

  /// Something changed in the archive of the Account [accountId].
  Future<void> changed(String accountId);

  /// How many files saved in the Files app the Instance of [accountId] does
  /// not have yet. They go with the location.
  Future<int> waiting(String accountId);

  /// Something was changed through the Files app; ask [takeChanges].
  Stream<void> get archiveChanged;

  /// What was changed through the Files app since the last call, also while
  /// the app was not running.
  Future<List<ArchiveChange>> takeChanges();
}

/// [FileLocations] over the channel of FileLocations.swift; iOS only.
class DeviceFileLocations implements FileLocations {
  const DeviceFileLocations();

  static const _channel = MethodChannel('paperless_ai/file_locations');

  @override
  bool get isSupported => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<void> publish(FileLocationsState state) =>
      _invoke<void>('publish', state.json);

  @override
  Future<void> changed(String accountId) => _invoke<void>('changed', accountId);

  @override
  Future<int> waiting(String accountId) async =>
      await _invoke<int>('waiting', accountId) ?? 0;

  @override
  Stream<void> get archiveChanged {
    if (!isSupported) return const Stream.empty();
    late final StreamController<void> changes;
    changes = StreamController(
      onListen: () => _channel.setMethodCallHandler((call) async {
        if (call.method == 'archiveChanged') changes.add(null);
      }),
      onCancel: () => _channel.setMethodCallHandler(null),
    );
    return changes.stream;
  }

  @override
  Future<List<ArchiveChange>> takeChanges() async => [
    for (final change
        in await _invoke<List<Object?>>('takeChanges') ?? const [])
      if (change case {
        'account': final String account,
        'document': final int document,
        'kind': final String kind,
      })
        ArchiveChange(
          accountId: account,
          documentId: document,
          kind: ArchiveChangeKind.values.byName(kind),
        ),
  ];

  Future<T?> _invoke<T>(String method, [String? argument]) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on MissingPluginException {
      // Not wired up (for example in a plain Flutter test).
      return null;
    }
  }
}

/// The app's [FileLocations]. Tests override it with a fake.
final fileLocationsProvider = Provider<FileLocations>(
  (ref) => const DeviceFileLocations(),
);

/// How many files would be lost with the location of the active Account, or
/// with those of every Account. One that cannot be told counts 0: it must
/// not keep anyone from signing out.
final fileLocationsWaitingProvider =
    Provider<Future<int> Function({bool everyAccount})>((ref) {
      return ({everyAccount = false}) async {
        final locations = ref.read(fileLocationsProvider);
        if (!locations.isSupported) return 0;
        final logger = ref.read(appLoggerProvider);
        final connection = ref.read(connectionControllerProvider).value;
        if (connection is! Connected) return 0;
        Future<int> count(String accountId) async {
          try {
            return await locations
                .waiting(accountId)
                .timeout(const Duration(seconds: 3));
          } on Object catch (error) {
            await logger.warning(
              'file-locations',
              'Could not count the files waiting in the Files app',
              detail: describeErrorForLog(error),
            );
            return 0;
          }
        }

        final counts = await Future.wait([
          for (final account
              in everyAccount ? connection.accounts : [connection.account])
            count(account.id),
        ]);
        return counts.fold<int>(0, (sum, waiting) => sum + waiting);
      };
    });

/// Tells the Files app that something changed in the archive of the active
/// Account, so that it looks for it. Best-effort: a failure is only logged.
final fileLocationsChangedProvider = Provider<void Function()>(
  (ref) => () {
    final locations = ref.read(fileLocationsProvider);
    if (!locations.isSupported) return;
    final accountId = AccountWork.start(ref).accountId;
    if (accountId == null) return;
    final logger = ref.read(appLoggerProvider);
    unawaited(
      Future(() async {
        try {
          await locations.changed(accountId);
        } on Object catch (error) {
          await logger.warning(
            'file-locations',
            'Could not tell the Files app about a change',
            detail: describeErrorForLog(error),
          );
        }
      }),
    );
  },
);
