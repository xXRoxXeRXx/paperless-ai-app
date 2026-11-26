import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'sections/about_settings.dart';
import 'sections/appearance_settings.dart';
import 'sections/cache_settings.dart';
import 'sections/connection_settings.dart';
import 'sections/language_settings.dart';
import 'sections/lock_settings.dart';

/// Settings: the user's choices for the app and its connection, one
/// [SettingsSection] per concern. Reachable with and without a
/// connection; sections about the connection hide themselves while
/// disconnected.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// The sections, top to bottom, each a heading over Ink cards: the look
  /// of the app, the connected Instance (with disconnecting), then the
  /// app's own preferences and what it is. A new section is one widget
  /// here.
  static const sections = <Widget>[
    AppearanceSettings(),
    ConnectionSettings(),
    LanguageSettings(),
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
            AppSpacingTokens.lg,
            0,
            AppSpacingTokens.lg,
            AppSpacingTokens.lg,
          ),
          children: sections,
        ),
      ),
    );
  }
}
