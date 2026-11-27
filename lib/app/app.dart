import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/locale/app_language.dart';
import '../core/theme/accent_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_mode_controller.dart';
import '../features/app_lock/presentation/app_lock_gate.dart';
import '../features/upload/presentation/shared_files_inbox.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_messenger.dart';
import 'router.dart';

/// Root widget. Wires theme, localisation and routing together.
///
/// [locale] forces a language (used by tests). When null the language
/// picked in Settings applies, else the device language, falling back to
/// English.
class PaperlessAiApp extends ConsumerWidget {
  const PaperlessAiApp({super.key, this.locale});

  final Locale? locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Files shared from other apps open the upload form.
    ref.watch(sharedFilesInboxProvider);
    final accent = ref.watch(accentProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: ref.watch(appMessengerProvider).key,
      theme: AppTheme.light(accent),
      darkTheme: AppTheme.dark(accent),
      themeMode: ref.watch(themeModeProvider),
      locale: locale ?? ref.watch(appLocaleProvider),
      // Not AppLocalizations.localizationsDelegates: gen-l10n still lists the
      // deprecated Flutter-SDK Material/Cupertino delegates, which widgets
      // from material_ui and cupertino_ui don't find.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        cupertino.GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveLocale,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => AppLockGate(child: child!),
    );
  }
}

/// Picks the first device language the app supports; English otherwise.
Locale resolveLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  for (final locale in preferred ?? const <Locale>[]) {
    for (final candidate in supported) {
      if (candidate.languageCode == locale.languageCode) return candidate;
    }
  }
  return const Locale('en');
}
