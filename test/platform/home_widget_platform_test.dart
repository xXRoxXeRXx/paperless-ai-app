import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

void main() {
  final androidWidget = File(
    'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
    'QuickActionsWidget.kt',
  ).readAsStringSync();
  final androidChannel = File(
    'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/'
    'HomeWidgetChannel.kt',
  ).readAsStringSync();
  final iosWidget = File('ios/QuickActionsWidget/QuickActionsWidget.swift')
      .readAsStringSync();
  final iosRunner = File('ios/Runner/HomeWidgetLaunch.swift')
      .readAsStringSync();

  for (final shortcut in AppShortcut.values) {
    test('the Android Widget has an icon for ${shortcut.name}', () {
      final match = RegExp('"${shortcut.type}" -> R\\.drawable\\.(\\w+)')
          .firstMatch(androidWidget);

      expect(match, isNotNull);
      final icon = File(
        'android/app/src/main/res/drawable/${match!.group(1)}.xml',
      );
      expect(icon.existsSync(), isTrue, reason: icon.path);
    });

    test('the iOS Widget has a symbol for ${shortcut.name}', () {
      expect(iosWidget, contains('case "${shortcut.type}": return "'));
    });
  }

  test('both platforms use the scheme and storage the app writes', () {
    final openApp = homeWidgetLink(null).toString();
    expect(androidChannel, contains('"$openApp"'));
    expect(iosWidget, contains('URL(string: "$openApp")'));
    expect(iosRunner, contains('static let scheme = "$homeWidgetScheme"'));

    // The App Group key the app writes is the one the extension reads.
    expect(iosRunner, contains('contentKey = "homeWidget.content"'));
    expect(iosWidget, contains('contentKey = "homeWidget.content"'));
  });

  test('iOS registers the Widget scheme, not the sign-on one, and turns '
      'links into routes nowhere', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(plist, contains('<string>$homeWidgetScheme</string>'));
    expect(
      plist,
      isNot(contains('<string>io.github.xxroxxerxx.paperlessai</string>')),
    );
    expect(
      plist,
      matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')),
    );
  });

  test('Android opens the app with an explicit intent and an extra, not a '
      'link the sign-on scheme could take', () {
    expect(
      androidChannel,
      contains('Intent(context, MainActivity::class.java)'),
    );
    expect(androidChannel, contains('.putExtra(EXTRA_LINK, link)'));
    expect(androidChannel, isNot(contains('setData(')));
    expect(androidChannel, isNot(contains('.data =')));
  });
}
