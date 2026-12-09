import 'dart:io';

import '../instance/instance_type.dart';

/// Where the app's source code lives.
const sourceRepositoryUrl = 'https://github.com/xXRoxXeRXx/paperless-ai-app';

/// Builds the GitHub "New Issue" URL pre-filled with a short environment
/// block (app version, platform, and connected Instance version if any).
Uri issueReportUri({
  String? appVersion,
  String? platform,
  String? instanceVersion,
  InstanceType instanceType = InstanceType.paperlessAi,
}) {
  final resolvedPlatform = platform ?? Platform.operatingSystem;
  final lines = <String>[
    '### Environment',
    '- App version: ${appVersion ?? 'unknown'}',
    '- Platform: $resolvedPlatform',
    if (instanceVersion != null && instanceVersion.isNotEmpty)
      '- ${instanceType.productName} version: $instanceVersion',
    '',
    '### Description',
    '',
  ];
  return Uri.https('github.com', '/xXRoxXeRXx/paperless-ai-app/issues/new', {
    'body': lines.join('\n'),
  });
}
