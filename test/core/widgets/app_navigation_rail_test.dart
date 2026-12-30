import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_navigation_bar.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: child),
  );

  testWidgets('renders M3 Expressive modal expanded rail tokens and items', (
    tester,
  ) async {
    var closed = 0;
    var tapped = '';

    await tester.pumpWidget(
      wrap(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppModalNavigationRail(
            closeTooltip: 'Close navigation menu',
            semanticLabel: 'Navigation menu',
            onClose: () => closed++,
            destinations: [
              AppNavigationRailDestination(
                label: 'Trash',
                icon: Icons.delete_outline,
                selectedIcon: Icons.delete,
                selected: true,
                onSelected: () => tapped = 'trash',
              ),
              AppNavigationRailDestination(
                label: 'Settings',
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                onSelected: () => tapped = 'settings',
              ),
            ],
          ),
        ),
      ),
    );

    final railSize = tester.getSize(find.byType(AppModalNavigationRail));
    expect(
      railSize.width,
      greaterThanOrEqualTo(AppNavigationRailTokens.minWidth),
    );
    expect(railSize.width, lessThanOrEqualTo(AppNavigationRailTokens.maxWidth));

    final colors = AppTheme.light().colorScheme;
    final container = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(AppModalNavigationRail),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(container.color, colors.surfaceContainer);
    expect(container.elevation, AppNavigationRailTokens.modalElevation);

    // Selected item uses selectedIcon + secondary label, inactive uses icon + onSurfaceVariant.
    expect(find.byIcon(Icons.delete), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

    final selectedText = tester.widget<Text>(find.text('Trash'));
    expect(selectedText.style?.color, colors.secondary);

    final unselectedText = tester.widget<Text>(find.text('Settings'));
    expect(unselectedText.style?.color, colors.onSurfaceVariant);

    // The Material 3 state layer: 8% hovered, 10% focused or pressed.
    final ink = tester.widget<InkWell>(
      find.ancestor(of: find.text('Settings'), matching: find.byType(InkWell)),
    );
    final stateLayer = colors.onSecondaryContainer;
    expect(ink.hoverColor, stateLayer.withValues(alpha: 0.08));
    expect(ink.focusColor, stateLayer.withValues(alpha: 0.1));
    expect(ink.splashColor, stateLayer.withValues(alpha: 0.1));
    expect(ink.highlightColor, stateLayer.withValues(alpha: 0.1));

    await tester.tap(find.text('Settings'));
    expect(tapped, 'settings');

    await tester.tap(find.byTooltip('Close navigation menu'));
    expect(closed, 1);
  });

  testWidgets('uses 3/4 width on phone screens and renders optional header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrap(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppModalNavigationRail(
            header: const Text('Paperless-AI'),
            closeTooltip: 'Close navigation menu',
            semanticLabel: 'Navigation menu',
            onClose: () {},
            destinations: [
              AppNavigationRailDestination(
                label: 'Settings',
                icon: Icons.settings_outlined,
                onSelected: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final railSize = tester.getSize(find.byType(AppModalNavigationRail));
    expect(railSize.width, 300.0);
    expect(find.text('Paperless-AI'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Paperless-AI')).dx,
      lessThan(tester.getTopLeft(find.byTooltip('Close navigation menu')).dx),
    );
  });

  group('the rail with the tabs', () {
    Future<void> pump(
      WidgetTester tester, {
      List<String> labels = const ['One', 'Two', 'Six'],
      Size size = const Size(1000, 800),
      double textScale = 1,
      ValueChanged<int>? onSelected,
    }) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: Row(
              children: [
                AppNavigationRail(
                  header: const SizedBox.square(
                    key: Key('header'),
                    dimension: 48,
                  ),
                  selectedIndex: 0,
                  onSelected: onSelected ?? (_) {},
                  destinations: [
                    for (final label in labels)
                      AppNavigationDestination(
                        label: label,
                        icon: Icons.circle_outlined,
                        selectedIcon: Icons.circle,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('has the sizes of the spec', (tester) async {
      await pump(tester);

      expect(tester.getSize(find.byType(AppNavigationRail)).width, 96);
      final header = tester.getRect(find.byKey(const Key('header')));
      expect(header.top, 44);
      expect(header.center.dx, 48);
      final icon = tester.getRect(find.byIcon(Icons.circle));
      expect(icon.size, const Size.square(24));
      // 40dp below the header, then 6dp and half of the 32dp pill.
      expect(icon.center, Offset(48, header.bottom + 40 + 6 + 16));
      expect(tester.getRect(find.text('One')).top, icon.center.dy + 16 + 4);
      // The next item: 64dp and the 4dp between them.
      expect(
        tester.getCenter(find.byIcon(Icons.circle_outlined).first).dy,
        icon.center.dy + 64 + 4,
      );
    });

    testWidgets('draws the pills inside what scrolls, so they are cut off '
        'with their icons', (tester) async {
      await pump(tester, size: const Size(844, 250));

      final scroll = find.descendant(
        of: find.byType(AppNavigationRail),
        matching: find.byType(SingleChildScrollView),
      );
      // Ink is painted on the closest Material.
      expect(
        find.descendant(
          of: scroll,
          matching: find.ancestor(
            of: find.byType(Ink).first,
            matching: find.byType(Material),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('selects by a tap anywhere on an item', (tester) async {
      final selected = <int>[];
      await pump(tester, onSelected: selected.add);

      await tester.tap(find.text('Two'));
      await tester.tapAt(
        Offset(4, tester.getCenter(find.byIcon(Icons.circle_outlined).last).dy),
      );
      expect(selected, [1, 2]);
    });

    testWidgets('tells screen readers which tab it is and which is selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);

      expect(
        tester.getSemantics(find.text('One')),
        isSemantics(
          label: 'One\nTab 1 of 3',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Six')),
        isSemantics(label: 'Six\nTab 3 of 3', isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('is 96dp wide, but where a language has a longer word', (
      tester,
    ) async {
      // The real type face: the test font is much wider.
      final roboto = FontLoader('Roboto');
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        roboto.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
      }
      await tester.runAsync(roboto.load);
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        await pump(
          tester,
          labels: [
            l10n.navOverview,
            l10n.navDocuments,
            l10n.navChat,
            l10n.shareLinks,
          ],
        );
        expect(
          tester.getSize(find.byType(AppNavigationRail)).width,
          // "compartilhamento" would break otherwise.
          locale.languageCode == 'pt' ? inInclusiveRange(97, 120) : 96,
          reason: '$locale',
        );
      }
    });

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('breaks no word in $locale, also at a large text size, and '
          'reaches every tab on a phone in landscape', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        final labels = [
          l10n.navOverview,
          l10n.navDocuments,
          l10n.navChat,
          l10n.shareLinks,
        ];
        for (final scale in [1.0, 2.0]) {
          await pump(
            tester,
            labels: labels,
            size: const Size(844, 390),
            textScale: scale,
          );
          for (final label in labels) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(label),
            );
            expect(
              paragraph.size.width,
              greaterThanOrEqualTo(
                paragraph.getMinIntrinsicWidth(double.infinity) - 0.01,
              ),
              reason: label,
            );
          }
          await tester.ensureVisible(find.text(labels.last));
          expect(
            tester.getRect(find.text(labels.last)).bottom,
            lessThanOrEqualTo(390),
          );
          expect(tester.takeException(), isNull);
        }
      });
    }
  });
}
