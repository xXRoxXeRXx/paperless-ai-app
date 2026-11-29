import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
      r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*@[0-9a-f]{40}\s+#\s+v\d+(?:\.\d+)*$',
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
}
