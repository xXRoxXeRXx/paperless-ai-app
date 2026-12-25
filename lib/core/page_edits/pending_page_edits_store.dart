import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../credentials/account.dart';
import '../preferences/preference_store.dart';

/// Edited pages of the Document [documentId] that the Instance still
/// processes: as task [taskId], or until the archived PDF no longer has
/// [archiveChecksum].
@immutable
class PendingPageEdit {
  const PendingPageEdit({
    required this.documentId,
    this.taskId,
    this.archiveChecksum,
    this.since,
  });

  final int documentId;
  final String? taskId;
  final String? archiveChecksum;

  /// When the edit was sent, which tells when to stop following it; null
  /// for edits stored before it was kept.
  final DateTime? since;

  PendingPageEdit withSince(DateTime since) => PendingPageEdit(
    documentId: documentId,
    taskId: taskId,
    archiveChecksum: archiveChecksum,
    since: since,
  );

  Map<String, Object?> toJson() => {
    'documentId': documentId,
    if (taskId != null) 'taskId': taskId,
    if (archiveChecksum != null) 'archiveChecksum': archiveChecksum,
    if (since case final since?) 'since': since.millisecondsSinceEpoch,
  };

  static PendingPageEdit? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['documentId'];
    final taskId = json['taskId'];
    final checksum = json['archiveChecksum'];
    if (id is! int) return null;
    return PendingPageEdit(
      documentId: id,
      taskId: taskId is String ? taskId : null,
      archiveChecksum: checksum is String ? checksum : null,
      since: switch (json['since']) {
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PendingPageEdit &&
      other.documentId == documentId &&
      other.taskId == taskId &&
      other.archiveChecksum == archiveChecksum &&
      other.since == since;

  @override
  int get hashCode => Object.hash(documentId, taskId, archiveChecksum, since);

  @override
  String toString() => 'PendingPageEdit($documentId)';
}

/// Where the page edits one Account's Instance still processes are kept on
/// the device, in the [PreferenceStore], so the app follows them to their
/// end after a restart. At most one per Document.
class PendingPageEditsStore {
  PendingPageEditsStore(this._prefs, {String accountId = Account.legacyId})
    : key = accountScoped('pending_page_edits', accountId);

  /// The preference key holding this Account's edits.
  final String key;

  final PreferenceStore _prefs;

  /// The change under way, if any: they run one after the other, so none
  /// is lost.
  Future<void>? _last;

  /// The stored edits; none when nothing is stored or it cannot be read.
  Future<List<PendingPageEdit>> read() async {
    final raw = await _prefs.getString(key);
    if (raw == null) return const [];
    try {
      final json = jsonDecode(raw);
      if (json is! List) return const [];
      return [for (final edit in json) ?PendingPageEdit.tryParse(edit)];
    } on FormatException {
      return const [];
    }
  }

  /// Keeps [edit], in place of an earlier one of its Document.
  Future<void> add(PendingPageEdit edit) => _change(
    (edits) => [
      for (final other in edits)
        if (other.documentId != edit.documentId) other,
      edit,
    ],
  );

  /// Forgets the edit of the Document [documentId].
  Future<void> remove(int documentId) => _change(
    (edits) => [
      for (final edit in edits)
        if (edit.documentId != documentId) edit,
    ],
  );

  /// Deletes every edit, as on sign-out.
  Future<void> clear() => _change((_) => const []);

  Future<void> _change(
    List<PendingPageEdit> Function(List<PendingPageEdit> edits) change,
  ) {
    Future<void> run() async {
      final edits = change(await read());
      if (edits.isEmpty) {
        await _prefs.remove(key);
      } else {
        await _prefs.setString(
          key,
          jsonEncode([for (final edit in edits) edit.toJson()]),
        );
      }
    }

    final done = _last?.then((_) => run()) ?? run();
    late final Future<void> last;
    void finished() {
      if (identical(_last, last)) _last = null;
    }

    _last = last = done.then((_) => finished(), onError: (_) => finished());
    return done;
  }
}

/// The store of the Account with the given id.
final pendingPageEditsStoreForAccountProvider =
    Provider.family<PendingPageEditsStore, String>(
      (ref, accountId) => PendingPageEditsStore(
        ref.watch(preferenceStoreProvider),
        accountId: accountId,
      ),
    );
