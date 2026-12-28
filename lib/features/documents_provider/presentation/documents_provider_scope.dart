import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../app_lock/presentation/app_lock_controller.dart';
import '../../documents/presentation/document_invalidation.dart';
import '../../documents/presentation/pinned_documents_controller.dart';
import '../../upload/presentation/upload_entry.dart';
import '../data/archive_browser.dart';
import '../data/archive_change_signal.dart';
import '../data/change_kept_notice.dart';
import '../data/provider_roots.dart';

/// The locations Android's file picker offers: one per Account, following
/// sign-ins, sign-outs and the app lock. Null until the Accounts and the
/// lock are read, so nothing wrong is published before.
final providerStateProvider = Provider.family<ProviderState?, AppLocalizations>(
  (ref, l10n) {
    final connection = ref.watch(connectionControllerProvider).value;
    final lock = ref.watch(
      appLockControllerProvider.select((lock) => lock.value?.settings),
    );
    if (connection == null || lock == null) return null;
    final canUpload = ref
        .watch(capabilitiesProvider)
        .current
        ?.upload
        .isAvailable;
    return ProviderState(
      roots: [
        if (connection case Connected(:final account, :final accounts))
          for (final a in accounts)
            ProviderRoot(
              accountId: a.id,
              summary: [
                ?a.userName,
                Uri.parse(a.credentials.url.toString()).host,
              ].join(' · '),
              canCreate: a.id == account.id ? canUpload : null,
            ),
      ],
      lockTimeout: lock.enabled ? lock.timeout : null,
      mimeTypes: DocumentsProviderTypes.accepted,
      unlockText: l10n.appLockUnlockReason,
    );
  },
);

/// Keeps the locations in Android's file picker in step with the app, and
/// the app's views in step with what other apps change there.
class DocumentsProviderScope extends ConsumerStatefulWidget {
  const DocumentsProviderScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DocumentsProviderScope> createState() =>
      _DocumentsProviderScopeState();
}

class _DocumentsProviderScopeState
    extends ConsumerState<DocumentsProviderScope> {
  late final StreamSubscription<ArchiveChange> _changes;
  late final AppLifecycleListener _lifecycle;

  /// Publishes go out one after another, so the last one stays.
  Future<void> _last = Future.value();

  @override
  void initState() {
    super.initState();
    _changes = ref
        .read(archiveChangeSignalProvider)
        .changes
        .listen((change) => ref.read(archiveChangeHandlerProvider)(change));
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_tellNotice()));
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    _lifecycle.dispose();
    super.dispose();
  }

  /// Says what the engine behind the file picker could not say by
  /// notification ([ChangeKeptNotice]), once signed in.
  Future<void> _tellNotice() async {
    final messenger = ref.read(appMessengerProvider);
    if ((_published?.roots ?? const []).isEmpty ||
        messenger.key.currentState == null) {
      return;
    }
    final uploads = ref.read(uploadEntryProvider);
    try {
      final notice = ChangeKeptNotice(ref.read(preferenceStoreProvider));
      if (!await notice.take()) return;
    } on Object {
      // Unreadable settings must not stop the app.
      return;
    }
    messenger.show(
      (l10n) => l10n.providerChangeKeptBody,
      actionLabel: (l10n) => l10n.uploadViewAction,
      onAction: uploads.openUploads,
      waitForCurrent: true,
    );
  }

  void _publish(ProviderState state) {
    final roots = ref.read(providerRootsProvider);
    final logger = ref.read(appLoggerProvider);
    _last = _last.then((_) async {
      try {
        await roots.publish(state);
      } on Object catch (error) {
        await logger.warning(
          'documents-provider',
          'Could not update the locations in the file picker',
          detail: describeErrorForLog(error),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      providerStateProvider(AppLocalizations.of(context)),
    );
    if (!identical(state, _published) && state != null) {
      final first = _published == null;
      _published = state;
      if (first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_tellNotice());
        });
      }
      _publish(state);
    }
    return widget.child;
  }

  ProviderState? _published;
}

/// Refreshes the views of the active Account after a change another app
/// made to one of its Documents. Another Account's views load anew when it
/// becomes active.
final archiveChangeHandlerProvider = Provider<void Function(ArchiveChange)>(
  (ref) => (change) {
    final work = AccountWork.start(ref);
    if (work.accountId != change.accountId) return;
    final invalidation = ref.read(documentInvalidationProvider);
    switch (change.kind) {
      case ArchiveChangeKind.added:
        invalidation.documentsAdded();
      case ArchiveChangeKind.details:
        invalidation.documentsChanged([change.documentId]);
      case ArchiveChangeKind.file:
        invalidation.documentFileChanged(change.documentId);
      case ArchiveChangeKind.deleted:
        // Its pin and Document Chat go here too: the app holds both in
        // memory and would keep showing them.
        unawaited(
          invalidation.documentsTrashed([change.documentId], work: work),
        );
        ref.invalidate(pinnedDocumentsProvider);
    }
  },
);
