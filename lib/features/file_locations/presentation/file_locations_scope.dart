import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/chat_history/chat_history_store.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../app_lock/presentation/app_lock_controller.dart';
import '../../chat/data/saved_chat.dart';
import '../../documents/presentation/pinned_documents_controller.dart';
import '../../documents_provider/data/archive_change_signal.dart';
import '../../documents_provider/presentation/documents_provider_scope.dart';
import '../data/changed_file_refresh.dart';
import '../data/file_locations.dart';

/// The locations the iOS Files app offers: one per Account, following
/// sign-ins, sign-outs, pins and the app lock. Null until the Accounts and
/// the lock are read, so nothing wrong is published before.
///
/// None while the app lock is on, as the system shows names and downloaded
/// files without asking, and none for an Account over plain HTTP, whose
/// address the extension cannot check (ADR 0009, ADR 0012).
final fileLocationsStateProvider =
    Provider.family<FileLocationsState?, AppLocalizations>((ref, l10n) {
      if (!ref.watch(fileLocationsProvider).isSupported) return null;
      final connection = ref.watch(connectionControllerProvider).value;
      final locked = ref.watch(
        appLockControllerProvider.select(
          (lock) => lock.value?.settings.enabled,
        ),
      );
      if (connection == null || locked == null) return null;
      if (locked || connection is! Connected) {
        return FileLocationsState(const []);
      }

      final capabilities = ref.watch(capabilitiesProvider).current;
      final pinned = switch (ref.watch(pinnedDocumentsProvider)) {
        // While it loads, it may still hold those of another Account.
        AsyncValue(isLoading: false, hasError: false, :final value?) => [
          for (final document in value) document.documentId,
        ],
        _ => null,
      };
      final uploadLibraryId = switch (ref.watch(uploadLibraryProvider)) {
        AsyncValue(isLoading: false, hasError: false, :final value) =>
          value?.id,
        _ => null,
      };
      final texts = (
        allDocuments: l10n.providerAllDocuments,
        libraries: l10n.connectionLibraries,
        savedViews: l10n.savedViews,
        correspondents: l10n.metadataTabCorrespondents,
        documentTypes: l10n.metadataTabDocumentTypes,
        tags: l10n.metadataTabTags,
        untitled: l10n.calendarUntitledDocument,
      );
      return FileLocationsState([
        for (final account in connection.accounts)
          if (Uri.parse(account.credentials.url.toString()) case final url
              when url.scheme == 'https')
            FileLocation(
              account: account,
              name: [?account.userName, url.host].join(' · '),
              texts: texts,
              rights:
                  account.id == connection.account.id && capabilities != null
                  ? (
                      hasLibraries: capabilities.hasLibraries,
                      libraries: capabilities.libraries,
                      readsSavedViews: capabilities.canReadSavedViews,
                      uploads: capabilities.upload.isAvailable,
                      edits: capabilities.canWrite,
                      deletes: capabilities.canDelete,
                      storesVersions: capabilities.canStoreVersion(),
                      writableLibraries: capabilities.uploadLibraries,
                      uploadLibraryId: uploadLibraryId,
                    )
                  : null,
              pinnedIds: account.id == connection.account.id ? pinned : null,
            ),
      ]);
    });

/// Keeps the locations in the iOS Files app in step with the app, and the
/// app's views in step with what is changed there.
class FileLocationsScope extends ConsumerStatefulWidget {
  const FileLocationsScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FileLocationsScope> createState() => _FileLocationsScopeState();
}

class _FileLocationsScopeState extends ConsumerState<FileLocationsScope> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<void> _changes;
  bool _started = false;

  /// Null again after a publish that failed.
  FileLocationsState? _published;

  /// Publishes go out one after another, so the last one stays.
  Future<void> _last = Future.value();

  @override
  void initState() {
    super.initState();
    // What others changed on the Instance shows up in the Files app then.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(_takeChanges());
        // Publishes again when the last time failed.
        if (_published == null) setState(() {});
        ref.read(fileLocationsChangedProvider)();
      },
    );
    _changes = ref
        .read(fileLocationsProvider)
        .archiveChanged
        .listen((_) => unawaited(_takeChanges()));
  }

  /// Refreshes the views after changes made in the Files app. Those of
  /// another Account load anew when it becomes active; only what the device
  /// keeps of its Documents is brought up to date here.
  Future<void> _takeChanges() async {
    final locations = ref.read(fileLocationsProvider);
    if (!locations.isSupported) return;
    final logger = ref.read(appLoggerProvider);
    try {
      final changes = await locations.takeChanges();
      if (!mounted) return;
      for (final change in changes) {
        // They are not told again: one that fails stops no other.
        try {
          await _takeOver(change);
        } on Object catch (error) {
          await logger.warning(
            'file-locations',
            'Could not take over a change from the Files app',
            detail: describeErrorForLog(error),
          );
        }
        if (!mounted) return;
      }
    } on Object catch (error) {
      await logger.warning(
        'file-locations',
        'Could not read the changes from the Files app',
        detail: describeErrorForLog(error),
      );
    }
  }

  Future<void> _takeOver(ArchiveChange change) async {
    final refresh = ref.read(changedFileRefreshProvider);
    final handle = ref.read(archiveChangeHandlerProvider);
    final connection = ref.read(connectionControllerProvider).value;
    if (connection is! Connected) return;
    final account = connection.accounts
        .where((a) => a.id == change.accountId)
        .firstOrNull;
    if (account == null) return;
    if (change.kind == ArchiveChangeKind.file) {
      try {
        await refresh(account, change.documentId);
      } finally {
        // Does nothing when another Account is active by now.
        if (mounted) handle(change);
      }
    } else if (account.id == connection.account.id) {
      handle(change);
    } else if (change.kind == ArchiveChangeKind.deleted) {
      final pins = ref.read(pinnedDocumentsStoreForAccountProvider(account.id));
      final chats = ref.read(chatHistoryStoreForAccountProvider(account.id));
      await pins.remove(change.documentId);
      await chats.delete(DocumentChatKey(change.documentId).id);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_changes.cancel());
    super.dispose();
  }

  void _publish(FileLocationsState state) {
    final locations = ref.read(fileLocationsProvider);
    final logger = ref.read(appLoggerProvider);
    _last = _last.then((_) async {
      try {
        await locations.publish(state);
      } on Object catch (error) {
        // Unless there is a newer one, it is published again on resume.
        if (identical(_published, state)) _published = null;
        await logger.warning(
          'file-locations',
          'Could not update the locations in the Files app',
          detail: describeErrorForLog(error),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      fileLocationsStateProvider(AppLocalizations.of(context)),
    );
    if (state != null && state != _published) {
      _published = state;
      _publish(state);
      if (!_started) {
        _started = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_takeChanges());
        });
      }
    }
    return widget.child;
  }
}
