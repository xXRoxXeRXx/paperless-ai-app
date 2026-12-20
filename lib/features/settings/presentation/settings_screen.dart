import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_info/app_version.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../watched_folders/presentation/watched_folder_settings.dart';
import 'sections/about_settings.dart';
import 'sections/appearance_settings.dart';
import 'sections/lock_settings.dart';
import 'sections/reminder_settings.dart';
import 'sections/upload_settings.dart';

/// Settings: the user's choices for the app, one group of rows per concern,
/// without headings. Reachable with and without a connection.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// The groups, top to bottom: the look of the app, Reminders (while the
  /// Calendar is available), the upload Library (while there are Libraries
  /// to choose from), Watched Folders (on Android, while uploads are
  /// allowed), app lock, support/about, and the version footer at the
  /// bottom.
  static const sections = <Widget>[
    AppearanceSettings(),
    ReminderSettings(),
    UploadSettings(),
    WatchedFolderSettings(),
    LockSettings(),
    AboutSettings(),
    _VersionFooter(),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: SafeArea(
        child: ListView(
          padding: listPagePadding.copyWith(top: AppSpacingTokens.sm),
          children: sections,
        ),
      ),
    );
  }
}

/// Subtle centred version and build number at the very bottom of Settings.
class _VersionFooter extends ConsumerWidget {
  const _VersionFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value;
    if (version == null || version.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacingTokens.xs,
        bottom: AppSpacingTokens.md,
      ),
      child: Text(
        l10n.aboutVersionFooter(l10n.appTitle, version),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
