import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_change_signal.dart';

const _core = 'ios/ArchiveCore/Sources/ArchiveCore';

String _read(String path) => File(path).readAsStringSync();

/// The value of [key] in the plist or entitlements file at [path].
String _value(String path, String key) => RegExp(
  '<key>$key</key>\\s*(<array>.*?</array>|<string>.*?</string>)',
  dotAll: true,
).firstMatch(_read(path))!.group(1)!.replaceAll(RegExp(r'\s+'), '');

Set<String> _matches(RegExp pattern, String text) => {
  for (final m in pattern.allMatches(text))
    [for (var i = 1; i <= m.groupCount; i++) m.group(i)].join(' '),
};

/// The Dart and Swift halves of the locations in the iOS Files app meet
/// only in names and tables; a difference would show on a device alone.
void main() {
  test('both halves use the same channel and methods', () {
    final dart = _read('lib/features/file_locations/data/file_locations.dart');
    final swift = _read('ios/Runner/FileLocations.swift');
    expect(dart, contains("MethodChannel('paperless_ai/file_locations')"));
    expect(swift, contains('"paperless_ai/file_locations"'));
    for (final method in ['publish', 'changed', 'waiting', 'takeChanges']) {
      expect(dart, matches(RegExp("_invoke<.+>\\('$method'")));
      expect(swift, contains('("$method", '));
    }
    expect(dart, contains("'archiveChanged'"));
    expect(swift, contains('invokeMethod("archiveChanged"'));
    expect(
      _matches(
        RegExp(r'^    case (\w+)$', multiLine: true),
        _read('$_core/ArchiveChange.swift').replaceAll('\r', ''),
      ),
      {for (final kind in ArchiveChangeKind.values) kind.name},
    );
    expect(
      _read('ios/Runner/AppDelegate.swift'),
      contains('FileLocations.register('),
    );
  });

  test('the app and the extension share one Keychain group, and the own '
      'group of the app stays the first', () {
    const own =
        r'<string>$(AppIdentifierPrefix)io.github.xxroxxerxx.paperlessAi</string>';
    const shared =
        r'<string>$(AppIdentifierPrefix)io.github.xxroxxerxx.paperlessAi.files</string>';
    const runner = 'ios/Runner/Runner.entitlements';
    const extension =
        'ios/FileProviderExtension/FileProviderExtension.entitlements';
    expect(
      _value(runner, 'keychain-access-groups'),
      '<array>$own$shared</array>',
    );
    expect(
      _value(extension, 'keychain-access-groups'),
      '<array>$shared</array>',
    );
    for (final plist in [
      'ios/Runner/Info.plist',
      'ios/FileProviderExtension/Info.plist',
    ]) {
      expect(_value(plist, 'FilesKeychainGroup'), shared);
    }
    // The other extensions have no need for credentials.
    for (final other in ['ShareExtension', 'QuickActionsWidget']) {
      expect(
        _read('ios/$other/$other.entitlements'),
        isNot(contains('keychain-access-groups')),
      );
    }
    const group = 'com.apple.security.application-groups';
    expect(_value(runner, group), _value(extension, group));
    expect(_read('$_core/FilesShared.swift'), contains('"FilesKeychainGroup"'));
  });

  test(
    'the extension is built from every file of ArchiveCore and embedded',
    () {
      final project = _read('ios/Runner.xcodeproj/project.pbxproj');
      final sources = RegExp(
        r'C80000322F00000100000001 /\* Sources \*/ = \{.*?files = \((.*?)\);',
        dotAll: true,
      ).firstMatch(project)!.group(1)!;
      for (final folder in [_core, 'ios/FileProviderExtension']) {
        for (final file in Directory(folder).listSync().whereType<File>()) {
          final name = file.uri.pathSegments.last;
          if (name.endsWith('.swift')) {
            expect(sources, contains('/* $name in Sources */'));
          }
        }
      }
      expect(
        project,
        contains(
          'FileProviderExtension.appex in Embed Foundation Extensions */,',
        ),
      );
      final info = _read('ios/FileProviderExtension/Info.plist');
      // The App Store takes an extension only with the version of the app.
      expect(info, contains(r'$(FLUTTER_BUILD_NAME)'));
      expect(info, contains(r'$(FLUTTER_BUILD_NUMBER)'));
      expect(info, contains('com.apple.fileprovider-nonui'));
    },
  );

  test('Saved View rules translate as in Dart', () {
    final dart = _read(
      'lib/features/documents/data/paperless_ngx/'
      'paperless_ngx_saved_views_json.dart',
    );
    final names = {
      for (final m in RegExp(r'const (_\w+) = (\d+);').allMatches(dart))
        m.group(1)!: m.group(2)!,
    };
    final rules = _matches(
      RegExp(r"^  (\w+): \('(\w+)', _Combine\.(\w+)\),$", multiLine: true),
      dart
          .replaceAll('\r', '')
          .replaceAllMapped(
            RegExp(r'^  (_\w+):', multiLine: true),
            (m) => '  ${names[m.group(1)]}:',
          ),
    );
    expect(rules, hasLength(greaterThan(30)));
    expect(
      _matches(
        RegExp(r'(\d+): \("(\w+)", \.(\w+)\)'),
        _read('$_core/PaperlessNgxSavedViews.swift'),
      ),
      rules,
    );
  });

  test('file names get the extensions of the uploadable types', () {
    expect(
      _matches(
        RegExp(r'\("(\w+)", "([^"]+)"\)'),
        _read('$_core/FileNames.swift'),
      ),
      {
        for (final extension in UploadFile.supportedExtensions)
          '$extension ${UploadFile.typeOf('x.$extension')}',
      },
    );
  });
}
