import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

const _scheme = 'io.github.xxroxxerxx.paperlessai.widget';

void main() {
  group('homeWidgetAction', () {
    test('takes each of the four actions', () {
      expect(
        homeWidgetAction('$_scheme://open/scanPaper'),
        AppShortcut.scanPaper,
      );
      expect(
        homeWidgetAction('$_scheme://open/uploadFile'),
        AppShortcut.uploadFile,
      );
      expect(
        homeWidgetAction('$_scheme://open/searchDocuments'),
        AppShortcut.searchDocuments,
      );
      expect(
        homeWidgetAction('$_scheme://open/archiveChat'),
        AppShortcut.archiveChat,
      );
    });

    test('reads the link of every action as that action', () {
      for (final shortcut in AppShortcut.values) {
        expect(homeWidgetAction(homeWidgetLink(shortcut).toString()), shortcut);
      }
    });

    test('ignores the link that only opens the app', () {
      expect(homeWidgetLink(null).toString(), '$_scheme://open');
      expect(homeWidgetAction('$_scheme://open'), isNull);
      expect(homeWidgetAction('$_scheme://open/'), isNull);
    });

    test('ignores anything else', () {
      for (final link in [
        '',
        'scanPaper',
        '$_scheme:scanPaper',
        '$_scheme://scanPaper',
        '$_scheme://other/scanPaper',
        '$_scheme://open/scanpaper',
        '$_scheme://open/deleteDocuments',
        '$_scheme://open/scanPaper/now',
        '$_scheme://open/scanPaper?upload=1',
        '$_scheme://open/scanPaper#x',
        '$_scheme://user@open/scanPaper',
        '$_scheme://open:80/scanPaper',
        'io.github.xxroxxerxx.paperlessai://open/scanPaper',
        'https://open/scanPaper',
        'ShareMedia-io.github.xxroxxerxx.paperlessAi://open/scanPaper',
      ]) {
        expect(homeWidgetAction(link), isNull, reason: link);
      }
    });
  });

  test('the content the Widget reads holds ids, titles and links only', () {
    const content = HomeWidgetContent(
      actions: [
        AppShortcutItem(AppShortcut.scanPaper, 'Scan paper'),
        AppShortcutItem(AppShortcut.searchDocuments, 'Search Documents'),
      ],
      openAppTitle: 'Open app',
    );

    expect(content.toJson(), {
      'actions': [
        {
          'id': 'scanPaper',
          'title': 'Scan paper',
          'link': '$_scheme://open/scanPaper',
        },
        {
          'id': 'searchDocuments',
          'title': 'Search Documents',
          'link': '$_scheme://open/searchDocuments',
        },
      ],
      'openApp': {'title': 'Open app', 'link': '$_scheme://open'},
    });
  });
}
