import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One Account as a location in Android's file picker.
@immutable
class ProviderRoot {
  const ProviderRoot({
    required this.accountId,
    required this.summary,
    this.canCreate,
  });

  final String accountId;

  /// The user and the host of the Instance, below the app's name.
  final String summary;

  /// Whether files may be saved there; null while the app does not know,
  /// which keeps what was last known.
  final bool? canCreate;

  Map<String, Object?> toJson() => {
    'account': accountId,
    'summary': summary,
    'canCreate': canCreate,
  };

  @override
  bool operator ==(Object other) =>
      other is ProviderRoot &&
      other.accountId == accountId &&
      other.summary == summary &&
      other.canCreate == canCreate;

  @override
  int get hashCode => Object.hash(accountId, summary, canCreate);
}

/// Everything the `DocumentsProvider` must know without starting Flutter:
/// the locations, the app lock and its own few texts. No secret.
@immutable
class ProviderState {
  const ProviderState({
    required this.roots,
    required this.lockTimeout,
    required this.mimeTypes,
    required this.unlockText,
  });

  final List<ProviderRoot> roots;

  /// How long an unlock lasts without use; null while the app lock is off.
  final Duration? lockTimeout;

  /// The file types the locations are offered for.
  final List<String> mimeTypes;
  final String unlockText;

  Map<String, Object?> toJson() => {
    'roots': [for (final root in roots) root.toJson()],
    'lockTimeoutSeconds': lockTimeout?.inSeconds,
    'mimeTypes': mimeTypes,
    'unlockText': unlockText,
  };
}

/// Hands the `DocumentsProvider` its [ProviderState] (device seam).
abstract interface class ProviderRoots {
  Future<void> publish(ProviderState state);
}

/// [ProviderRoots] over the channel of MainActivity.kt; Android only.
class DeviceProviderRoots implements ProviderRoots {
  const DeviceProviderRoots();

  static const _channel = MethodChannel(
    'paperless_ai/documents_provider_roots',
  );

  @override
  Future<void> publish(ProviderState state) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('publish', state.toJson());
    } on MissingPluginException {
      // Not wired up (for example in a plain Flutter test).
    }
  }
}

/// The app's [ProviderRoots]. Tests override it with a fake.
final providerRootsProvider = Provider<ProviderRoots>(
  (ref) => const DeviceProviderRoots(),
);
