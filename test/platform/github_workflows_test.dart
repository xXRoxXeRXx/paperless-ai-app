import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _pinnedRefPattern = r'@[0-9a-f]{40}\s+#\s+v\d+(?:\.\d+)*';

List<File> _workflowFiles() {
  final dir = Directory('.github/workflows');
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

List<String>? _topLevelPermissions(File file) {
  final lines = file.readAsLinesSync();
  final start = lines.indexWhere(
    (l) => RegExp(r'^permissions:\s*(?:\{\})?\s*$').hasMatch(l),
  );
  if (start == -1) return null;
  if (lines[start].contains('{}')) return const [];

  final entries = <String>[];
  for (var i = start + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
    if (!line.startsWith(' ') && !line.startsWith('\t')) break;
    entries.add(line.trim());
  }
  return entries;
}

void main() {
  test('all third-party GitHub Actions are pinned to 40-char commit SHAs '
      'with version comments', () {
    final workflows = _workflowFiles();
    expect(workflows, isNotEmpty);

    final usesLine = RegExp(r'^\s*-?\s*uses:\s*(.+)$');
    final pinnedAction = RegExp(
      r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*'
      '$_pinnedRefPattern\$',
    );

    var checkedCount = 0;
    for (final file in workflows) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final match = usesLine.firstMatch(lines[i]);
        if (match == null) continue;
        final actionRef = match.group(1)!.trim();

        checkedCount++;
        expect(
          actionRef,
          matches(pinnedAction),
          reason: '${file.path}:${i + 1} has unpinned action "$actionRef"',
        );
      }
    }

    expect(checkedCount, greaterThan(0));
  });

  test('every workflow declares top-level permissions and CI is read-only', () {
    final workflows = _workflowFiles();
    expect(workflows, isNotEmpty);

    for (final file in workflows) {
      final permissions = _topLevelPermissions(file);
      expect(
        permissions,
        isNotNull,
        reason: '${file.path} must declare a top-level permissions block',
      );
    }

    final ciPermissions = _topLevelPermissions(
      File('.github/workflows/ci.yml'),
    );
    expect(ciPermissions, equals(['contents: read']));
  });

  test('release workflow attests build provenance for the APK and AAB', () {
    final releaseFile = File('.github/workflows/release.yml');
    final releasePermissions = _topLevelPermissions(releaseFile);
    expect(
      releasePermissions,
      containsAll([
        'contents: write',
        'id-token: write',
        'attestations: write',
      ]),
    );

    final content = releaseFile.readAsStringSync();
    expect(
      content,
      contains(r'APK_NAME: paperless-ai-${{ github.ref_name }}-android.apk'),
    );
    expect(
      content,
      contains(
        r'AAB_NAME: paperless-ai-${{ github.ref_name }}-android-playstore.aab',
      ),
    );
    expect(
      content,
      matches(
        RegExp(
          r'uses:\s*actions/attest-build-provenance'
          '$_pinnedRefPattern'
          r'\r?\n\s+with:\r?\n'
          r'\s+subject-path:\s*\|\r?\n'
          r'\s+release-artifacts/\$\{\{\s*env\.APK_NAME\s*\}\}\r?\n'
          r'\s+release-artifacts/\$\{\{\s*env\.AAB_NAME\s*\}\}',
        ),
      ),
    );
  });

  test('release workflow generates and attaches a CycloneDX SBOM', () {
    final content = File('.github/workflows/release.yml').readAsStringSync();

    expect(
      content,
      contains(r'SBOM_NAME: paperless-ai-${{ github.ref_name }}-sbom.cdx.json'),
    );
    expect(
      content,
      matches(
        RegExp(
          r'uses:\s*anchore/sbom-action'
          '$_pinnedRefPattern'
          r'\r?\n\s+with:\r?\n'
          r'(?:\s+\S.*\r?\n)*?'
          r'\s+format:\s*cyclonedx-json\b',
        ),
      ),
    );
    expect(content, contains(r'output-file: ${{ env.SBOM_NAME }}'));
    expect(content, contains('upload-release-assets: false'));
    expect(
      content,
      matches(
        RegExp(
          r'uses:\s*softprops/action-gh-release'
          '$_pinnedRefPattern'
          r'\r?\n[\s\S]*?files:\s*\|\r?\n'
          r'(?:\s+\S.*\r?\n)*?'
          r'\s+release-artifacts/\$\{\{\s*env\.SBOM_NAME\s*\}\}',
        ),
      ),
    );
  });
}
