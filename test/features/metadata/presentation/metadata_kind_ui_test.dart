import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/presentation/metadata_kind_ui.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('MetadataKind.hasColor is true only for tags', () {
    expect(MetadataKind.tags.hasColor, isTrue);
    expect(MetadataKind.correspondents.hasColor, isFalse);
    expect(MetadataKind.documentTypes.hasColor, isFalse);
  });

  test(
    'MetadataKindUi provides distinct visuals and labels for every kind',
    () {
      final icons = <IconData>{};
      final tones = <AppIconTone>{};

      for (final kind in MetadataKind.values) {
        final ui = kind.ui(l10n);
        icons.add(ui.icon);
        tones.add(ui.tone);
        expect(ui.tabLabel, isNotEmpty);
        expect(ui.searchHint, isNotEmpty);
        expect(ui.addLabel, isNotEmpty);
        expect(ui.editLabel, isNotEmpty);
        expect(ui.deleteTitle, isNotEmpty);
        expect(ui.emptyTitle, isNotEmpty);
      }

      expect(icons.length, MetadataKind.values.length);
      expect(tones.length, MetadataKind.values.length);
    },
  );
}
