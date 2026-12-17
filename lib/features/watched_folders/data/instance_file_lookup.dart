import '../../../core/capabilities/capabilities.dart';
import '../../upload/data/upload_repository.dart';

export '../../upload/data/upload_repository.dart' show FileChecksums;

/// Tells which files the Account's Instance already holds, so a sync does
/// not upload them.
abstract interface class InstanceFileLookup {
  /// The SHA-256 of each of [files] the Instance holds; empty when it
  /// cannot tell. Never throws: the upload's answer decides then.
  Future<Set<String>> held(List<FileChecksums> files);
}

/// [InstanceFileLookup] through the Account's [UploadRepository], where
/// its Capabilities allow one ([Capabilities.canLookUpFiles]).
class RepositoryFileLookup implements InstanceFileLookup {
  RepositoryFileLookup(this._repository, {required this._capabilities});

  final UploadRepository _repository;

  /// The Account's Capabilities; null when they are not known.
  final Future<Capabilities?> Function() _capabilities;

  @override
  Future<Set<String>> held(List<FileChecksums> files) async {
    if (files.isEmpty) return const {};
    try {
      final capabilities = await _capabilities();
      if (capabilities == null || !capabilities.canLookUpFiles) {
        return const {};
      }
      return await _repository.filesHeld(files);
    } on Object {
      // Unreachable, refused or not understood: the files are uploaded,
      // and the Instance's answer to that says whether it had them.
      return const {};
    }
  }
}
