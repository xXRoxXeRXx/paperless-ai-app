import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

void main() {
  // Upload file is offered by the Widget only and has no app icon image.
  for (final shortcut in AppShortcut.values.where((s) => s.icon != null)) {
    test('the ${shortcut.name} Shortcut has an Android icon the launcher '
        'masks like its own', () {
      final icon = File(
        'android/app/src/main/res/drawable/${shortcut.icon}.xml',
      );

      expect(icon.existsSync(), isTrue, reason: icon.path);
      expect(icon.readAsStringSync(), contains('<adaptive-icon'));
    });

    test('release builds keep the ${shortcut.name} Shortcut icon', () {
      // The plugin finds the icon by name only, so resource shrinking
      // would drop it from release builds without this.
      final keep = File('android/app/src/main/res/raw/keep.xml');

      expect(keep.existsSync(), isTrue, reason: keep.path);
      final kept = keep.readAsStringSync();
      expect(kept, contains('@drawable/${shortcut.icon}'));
      expect(kept, contains('@drawable/${shortcut.icon}_glyph'));
    });

    test('the ${shortcut.name} Shortcut has an iOS template icon', () {
      final contents = File(
        'ios/Runner/Assets.xcassets/${shortcut.icon}.imageset/Contents.json',
      );

      expect(contents.existsSync(), isTrue, reason: contents.path);
      final json = jsonDecode(contents.readAsStringSync()) as Map;
      final properties = json['properties'] as Map;
      // A template image takes the colour iOS gives Home Screen actions.
      expect(properties['template-rendering-intent'], 'template');
      final image = (json['images'] as List).single as Map;
      expect(
        File(
          'ios/Runner/Assets.xcassets/${shortcut.icon}.imageset/'
          '${image['filename']}',
        ).existsSync(),
        isTrue,
      );
    });
  }
}
