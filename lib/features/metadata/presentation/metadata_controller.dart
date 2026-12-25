import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/account_work.dart';
import '../../documents/presentation/document_invalidation.dart';
import '../data/metadata_repository.dart';

/// Loads and mutates one [MetadataKind] collection from the Instance and keeps
/// Document metadata and list views in sync after writes. Once the user left
/// the Account ([AccountWork]), nothing is refreshed and a failed change is an
/// [AccountChanged].
class MetadataListController extends AsyncNotifier<List<MetadataItem>> {
  MetadataListController(this.kind);

  final MetadataKind kind;

  @override
  Future<List<MetadataItem>> build() async {
    final repository = ref.watch(metadataRepositoryProvider);
    if (repository == null) return const [];
    return repository.fetch(kind);
  }

  /// Reloads this collection from the Instance. Throws on failure so
  /// pull-to-refresh can report it while keeping the currently shown list;
  /// stays silent once the user left the Account.
  Future<void> refresh() async {
    final work = AccountWork.start(ref);
    final repository = work.read(metadataRepositoryProvider);
    if (repository == null) return;
    try {
      final items = await work.send(() => repository.fetch(kind));
      if (ref.mounted && !work.isCutOff) state = AsyncData(items);
    } on AccountChanged {
      // The list of the Account active now loads by itself.
    }
  }

  /// Creates an entry, reloads the list and invalidates Document metadata.
  Future<MetadataItem> create({
    required String name,
    int? libraryId,
    String? colorHex,
  }) async {
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    final created = await work.send(
      () => repository.create(
        kind,
        name: name,
        libraryId: libraryId,
        colorHex: colorHex,
      ),
    );
    await _afterMutation(
      work,
      repository,
      (invalidation) => invalidation.metadataCreated(),
    );
    return created;
  }

  /// Updates an existing entry, reloads the list and invalidates Document
  /// metadata and list views so renamed items show up everywhere.
  Future<void> updateItem(
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) async {
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    await work.send(
      () => repository.update(
        kind,
        id,
        name: name,
        colorHex: colorHex,
        clearColor: clearColor,
      ),
    );
    await _afterMutation(
      work,
      repository,
      (invalidation) => invalidation.metadataChanged(),
    );
  }

  /// Deletes an entry, reloads the list and invalidates Document metadata and
  /// list views.
  Future<void> deleteItem(int id) async {
    final work = AccountWork.start(ref);
    final repository = _repositoryOf(work);
    await work.send(() => repository.delete(kind, id));
    await _afterMutation(
      work,
      repository,
      (invalidation) => invalidation.metadataChanged(),
    );
  }

  MetadataRepository _repositoryOf(AccountWork work) {
    final repository = work.read(metadataRepositoryProvider);
    if (repository == null) throw StateError('Not connected');
    return repository;
  }

  /// Tells [DocumentInvalidation] what [happened], then reloads the list.
  Future<void> _afterMutation(
    AccountWork work,
    MetadataRepository repository,
    void Function(DocumentInvalidation invalidation) happened,
  ) async {
    if (!ref.mounted || !work.isActive) return;
    happened(ref.read(documentInvalidationProvider));
    try {
      final items = await work.send(() => repository.fetch(kind));
      if (ref.mounted && !work.isCutOff) state = AsyncData(items);
    } catch (_) {
      if (ref.mounted && work.isActive) ref.invalidateSelf();
    }
  }
}

/// The loaded items of one [MetadataKind] across all readable Libraries.
final metadataItemsProvider = AsyncNotifierProvider.autoDispose
    .family<MetadataListController, List<MetadataItem>, MetadataKind>(
      MetadataListController.new,
      retry: (_, _) => null,
    );
