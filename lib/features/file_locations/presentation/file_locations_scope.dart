import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../app_lock/presentation/app_lock_controller.dart';
import '../../documents/presentation/pinned_documents_controller.dart';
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
                    )
                  : null,
              pinnedIds: account.id == connection.account.id ? pinned : null,
            ),
      ]);
    });

/// Keeps the locations in the iOS Files app in step with the app.
class FileLocationsScope extends ConsumerStatefulWidget {
  const FileLocationsScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FileLocationsScope> createState() => _FileLocationsScopeState();
}

class _FileLocationsScopeState extends ConsumerState<FileLocationsScope> {
  late final AppLifecycleListener _lifecycle;
  FileLocationsState? _published;

  /// Publishes go out one after another, so the last one stays.
  Future<void> _last = Future.value();

  @override
  void initState() {
    super.initState();
    // What others changed on the Instance shows up in the Files app then.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(fileLocationsChangedProvider)(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _publish(FileLocationsState state) {
    final locations = ref.read(fileLocationsProvider);
    final logger = ref.read(appLoggerProvider);
    _last = _last.then((_) async {
      try {
        await locations.publish(state);
      } on Object catch (error) {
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
    }
    return widget.child;
  }
}
