import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/source_repository.dart';
import 'package:paperless_ai/core/instance/instance_type.dart';

void main() {
  String body(Uri uri) => uri.queryParameters['body']!;

  test('an issue report names the Paperless-AI version', () {
    final uri = issueReportUri(
      appVersion: '1.0.0 (1)',
      platform: 'android',
      instanceVersion: '4.8.0',
    );
    expect(body(uri), contains('- Paperless-AI version: 4.8.0'));
  });

  test('an issue report names the Paperless-ngx version', () {
    final uri = issueReportUri(
      platform: 'ios',
      instanceVersion: '2.20.0',
      instanceType: InstanceType.paperlessNgx,
    );
    expect(body(uri), contains('- Paperless-ngx version: 2.20.0'));
    expect(body(uri), isNot(contains('Paperless-AI')));
  });

  test('an issue report without a connection names no version', () {
    final uri = issueReportUri(platform: 'ios');
    expect(body(uri), isNot(contains('Paperless')));
  });
}
