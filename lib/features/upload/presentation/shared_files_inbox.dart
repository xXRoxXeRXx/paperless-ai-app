import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/upload/share_intake.dart';
import '../../../core/upload/upload_file.dart';
import '../../app_lock/presentation/app_lock_controller.dart';
import 'upload_entry.dart';

/// Takes the files other apps share, at app start or while it runs, and
/// opens them in the upload form of the active Account once the app is
/// connected and past its start-up screen. Shares that arrive before that
/// wait here, and so do shares while another Account is being added or
/// its Capabilities are being detected. Without the upload Capability the
/// files are dropped and the user is told why. While the app lock holds,
/// or before it is known whether it holds, shares wait until the owner
/// unlocks. Signing out drops the shares still waiting.
class SharedFilesInbox {
  SharedFilesInbox(this._ref) : _intake = _ref.read(shareIntakeProvider) {
    _subscription = _intake.sharedFiles.listen(_receive, onError: _onError);
    unawaited(_intake.initialFiles().then(_receive, onError: _onError));

    final router = _ref.read(routerProvider);
    router.routerDelegate.addListener(_deliverLater);
    _ref.listen<ConnectionStatus?>(
      connectionControllerProvider.select((c) => c.value),
      _dropOnSignOut,
    );
    _ref.listen(capabilitiesProvider, (_, _) => _deliverLater());
    _ref.listen(appLockControllerProvider, (_, _) => _deliverLater());
    _ref.onDispose(() {
      router.routerDelegate.removeListener(_deliverLater);
      unawaited(_subscription.cancel());
    });
  }

  final Ref _ref;
  final ShareIntake _intake;
  late final StreamSubscription<SharedBatch> _subscription;
  final List<UploadFile> _waiting = [];

  /// Keeps the files of a share the app uploads; the share menu may also
  /// hand over other files sent along with them. Unreadable files are skipped and
  /// reported; a share with no supported files is explained.
  void _receive(SharedBatch batch) {
    if (batch.isEmpty) return;
    if (batch.skipped > 0) {
      _ref
          .read(appMessengerProvider)
          .show(
            (l10n) => l10n.shareFilesSkipped(batch.skipped),
            waitForCurrent: true,
          );
    }
    if (batch.files.isEmpty) return;
    final supported = batch.files.where((f) => f.isUploadable).toList();
    // Files of a type the app does not upload are not needed any more.
    _release(batch.files.where((f) => !f.isUploadable).toList());
    if (supported.isEmpty) {
      if (batch.skipped == 0) {
        _ref
            .read(appMessengerProvider)
            .show((l10n) => l10n.shareNothingToUpload, waitForCurrent: true);
      }
      return;
    }
    _waiting.addAll(supported);
    _deliver();
  }

  /// Lets the intake delete the copies of [files], which are staged or
  /// dropped.
  void _release(List<UploadFile> files) {
    if (files.isNotEmpty) unawaited(_intake.release(files));
  }

  /// Drops the waiting files when the Account that was active is signed
  /// out of: they must not reach the next one.
  void _dropOnSignOut(ConnectionStatus? previous, ConnectionStatus? next) {
    if (previous is! Connected || _waiting.isEmpty) return;
    final id = previous.account.id;
    if (next is Connected && next.accounts.any((a) => a.id == id)) return;
    final files = List.of(_waiting);
    _waiting.clear();
    _release(files);
  }

  void _onError(Object error, StackTrace _) {
    unawaited(
      _ref
          .read(appLoggerProvider)
          .warning(
            'upload',
            'Failed to read shared files',
            detail: describeErrorForLog(error),
          ),
    );
  }

  /// The router moves while the new connection is still being handed to
  /// the providers that depend on it; delivering right then could stage
  /// the files with the client of the previous connection.
  void _deliverLater() => scheduleMicrotask(_deliver);

  /// Opens the waiting files once the router shows a connected screen and
  /// the app is unlocked.
  void _deliver() {
    if (_waiting.isEmpty) return;
    final lock = _ref.read(appLockControllerProvider).value;
    if (lock == null || lock.locked) return;
    final connected =
        _ref.read(connectionControllerProvider).value is Connected;
    final location = _ref.read(routerProvider).state.matchedLocation;
    if (!connected || !location.startsWith(AppRoutes.home)) return;
    // While another Account is being added, the files wait for it.
    if (location == AppRoutes.addAccount) return;
    // Until the Capabilities of this connection are known, or known again
    // after detection failed, the files wait for them.
    final caps = _ref.read(capabilitiesProvider).current;
    if (caps == null) return;
    final files = List.of(_waiting);
    _waiting.clear();
    final upload = caps.upload;
    if (!upload.isAvailable) {
      // Staged, they would only fail to upload.
      _ref
          .read(appMessengerProvider)
          .show(
            (l10n) => l10n.shareUploadNotAllowed(
              unavailableReasonText(
                l10n,
                upload,
                missingPermission: l10n.accessUploadMissingPermission,
              )!,
            ),
            waitForCurrent: true,
          );
      _release(files);
      return;
    }
    unawaited(
      _ref
          .read(uploadEntryProvider)
          .enqueue(files, waitForCurrentMessage: true)
          .whenComplete(() => _release(files)),
    );
  }
}

/// The app's [SharedFilesInbox]. Watched by the root widget, so it listens
/// for shares as long as the app runs.
final sharedFilesInboxProvider = Provider<SharedFilesInbox>(
  SharedFilesInbox.new,
);
