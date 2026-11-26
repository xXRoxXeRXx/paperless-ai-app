import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The installed app's version for people, for example `0.1.0 (1)`: the
/// version name and the build number (device seam; tests override it).
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version} (${info.buildNumber})';
});

/// Where the app's source code lives.
const sourceRepositoryUrl = 'https://github.com/xXRoxXeRXx/paperless-ai-app';

/// The licence the app is published under (see `LICENSE`).
const appLicenceName = 'MIT License';
