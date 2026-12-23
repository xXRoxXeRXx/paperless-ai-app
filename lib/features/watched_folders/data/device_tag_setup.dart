import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info/device_name.dart';
import '../../../core/background/device_state.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/paperless_ngx_client.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../upload/data/paperless_ai/paperless_ai_upload_repository.dart'
    show paperlessAiTagName;

/// What came of setting up a device tag.
sealed class DeviceTagSetupResult {
  const DeviceTagSetupResult();
}

/// The tag is ready: uploads from the folder carry [tag].
final class DeviceTagReady extends DeviceTagSetupResult {
  const DeviceTagReady(this.tag);

  final DeviceTag tag;
}

/// Paperless-ngx has no tag of that name, and the user may not add tags
/// (`add_tag`): the option stays off.
final class DeviceTagNotAllowed extends DeviceTagSetupResult {
  const DeviceTagNotAllowed();
}

/// Sets up the tag the uploads of a Watched Folder carry, while the app is
/// open: never in the background run.
abstract interface class DeviceTagSetup {
  /// Whether a tag that does not exist yet can be made: always on
  /// Paperless-AI, which makes it on the first upload; on Paperless-ngx only
  /// with `add_tag`.
  bool get canAddTags;

  /// Makes the tag named [name] ready. Throws an [InstanceError] when a
  /// request fails.
  Future<DeviceTagSetupResult> setUp(String name);
}

/// Paperless-AI takes the tag's name with each upload and makes the tag
/// when it is missing, so nothing is asked beforehand. The names go in one
/// field, joined by commas, so the name is kept without them
/// ([paperlessAiTagName]): the tag the folder shows is the one made.
class PaperlessAiDeviceTagSetup implements DeviceTagSetup {
  const PaperlessAiDeviceTagSetup();

  @override
  bool get canAddTags => true;

  @override
  Future<DeviceTagSetupResult> setUp(String name) async =>
      DeviceTagReady(DeviceTag(name: paperlessAiTagName(name)));
}

/// Paperless-ngx takes a tag's id: an existing tag of that name is used,
/// else one is added (`POST /api/tags/`) when the user may.
class PaperlessNgxDeviceTagSetup implements DeviceTagSetup {
  const PaperlessNgxDeviceTagSetup(this._client, {required this.canAddTags});

  final PaperlessNgxClient _client;

  @override
  final bool canAddTags;

  /// Paperless-ngx's `matching_algorithm` for None: the tag is given only
  /// by the upload, never matched to other Documents.
  static const noMatching = 0;

  @override
  Future<DeviceTagSetupResult> setUp(String name) async {
    final trimmed = name.trim();
    if (await _find(trimmed) case final id?) {
      return DeviceTagReady(DeviceTag(name: trimmed, id: id));
    }
    if (!canAddTags) return const DeviceTagNotAllowed();
    final json = await _client.postJson('/api/tags/', {
      'name': trimmed,
      'matching_algorithm': noMatching,
    });
    final id = json is Map ? json['id'] : null;
    if (id is! int) throw const NotPaperlessAiError();
    return DeviceTagReady(DeviceTag(name: trimmed, id: id));
  }

  /// The id of the tag named [name], case ignored; null when there is
  /// none, or the user may not list tags.
  Future<int?> _find(String name) async {
    final Object? json;
    try {
      json = await _client.getJson(
        '/api/tags/',
        query: {'name__iexact': name, 'page_size': '1'},
      );
    } on ForbiddenError {
      return null;
    }
    final results = json is Map ? json['results'] : null;
    if (results is! List) throw const NotPaperlessAiError();
    for (final tag in results) {
      if (tag case {'id': final int id}) return id;
    }
    return null;
  }
}

/// The active Account's [DeviceTagSetup]; null while disconnected.
final deviceTagSetupProvider = Provider<DeviceTagSetup?>((ref) {
  return switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection() => const PaperlessAiDeviceTagSetup(),
    PaperlessNgxConnection(:final client) => PaperlessNgxDeviceTagSetup(
      client,
      canAddTags:
          ref.watch(capabilitiesProvider).current?.tagRights.add ?? false,
    ),
    null => null,
  };
});

/// The name suggested for the device tag: the name the user gave the
/// device, else its model.
final suggestedDeviceTagNameProvider = FutureProvider<String>((ref) async {
  final name = await ref.read(deviceStateProvider).deviceName();
  if (name != null && name.trim().isNotEmpty) return name.trim();
  return ref.read(deviceNameProvider.future);
});
