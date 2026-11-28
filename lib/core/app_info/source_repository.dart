import 'dart:io';

/// Where the app's source code lives.
const sourceRepositoryUrl = 'https://github.com/xXRoxXeRXx/paperless-ai-app';

/// Builds the GitHub "New Issue" URL pre-filled with a short environment
/// block (app version, platform, and connected Instance version if any).
Uri issueReportUri({
  String? appVersion,
  String? platform,
  String? instanceVersion,
}) {
  final resolvedPlatform = platform ?? Platform.operatingSystem;
  final lines = <String>[
    '### Environment',
    '- App version: ${appVersion ?? 'unknown'}',
    '- Platform: $resolvedPlatform',
    if (instanceVersion != null && instanceVersion.isNotEmpty)
      '- Paperless-AI version: $instanceVersion',
    '',
    '### Description',
    '',
  ];
  return Uri.https(
    'github.com',
    '/xXRoxXeRXx/paperless-ai-app/issues/new',
    {'body': lines.join('\n')},
  );
}
