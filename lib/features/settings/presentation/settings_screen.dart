import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'sections/about_settings.dart';
import 'sections/appearance_settings.dart';
import 'sections/cache_settings.dart';
import 'sections/connection_settings.dart';
import 'sections/lock_settings.dart';

/// Settings: the user's choices for the app and its connection, one
/// group of rows per concern, without headings. Reachable with and
/// without a connection; the connection's group hides itself while
/// disconnected.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// The groups, top to bottom: the look of the app, the connected
  /// Instance (with disconnecting), then the app's own preferences and
  /// what it is. A new group is one widget here.
  static const sections = <Widget>[
    AppearanceSettings(),
    ConnectionSettings(),
    LockSettings(),
    CacheSettings(),
    AboutSettings(),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacingTokens.md,
            AppSpacingTokens.sm,
            AppSpacingTokens.md,
            0,
          ),
          children: sections,
        ),
      ),
    );
  }
}
