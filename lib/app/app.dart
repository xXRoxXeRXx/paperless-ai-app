import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/resolve_locale.dart';
import '../core/theme/accent_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/app_tokens.dart';
import '../core/theme/theme_mode_controller.dart';
import '../core/widgets/app_edge_to_edge_scaffold.dart';
import '../features/app_lock/presentation/app_lock_gate.dart';
import '../features/calendar/presentation/calendar_reminders_scope.dart';
import '../features/documents/presentation/document_page_edit_controller.dart';
import '../features/documents_provider/presentation/documents_provider_scope.dart';
import '../features/file_locations/presentation/file_locations_scope.dart';
import '../features/shortcuts/presentation/app_shortcuts_scope.dart';
import '../features/store_review/presentation/review_prompt_triggers.dart';
import '../features/upload/presentation/shared_files_inbox.dart';
import '../features/watched_folders/presentation/watched_folders_scope.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_messenger.dart';
import 'router.dart';

export '../core/l10n/resolve_locale.dart' show resolveLocale;

/// Root widget. Wires theme, localisation and routing together.
///
/// [locale] forces a language (used by tests). When null the app follows
/// the device language, falling back to English.
class PaperlessAiApp extends ConsumerWidget {
  const PaperlessAiApp({super.key, this.locale});

  final Locale? locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Files shared from other apps open the upload form.
    ref.watch(sharedFilesInboxProvider);
    // Page edits the Instance still processed when the app was closed.
    ref.watch(pageEditResumeProvider);
    // Asks for a store review at a good moment.
    ref.watch(reviewPromptTriggersProvider);
    final accent = ref.watch(accentProvider);
    final systemSeed = ref.watch(resolvedSystemSeedProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: ref.watch(appMessengerProvider).key,
      theme: AppTheme.light(accent, systemSeed),
      darkTheme: AppTheme.dark(accent, systemSeed),
      themeMode: ref.watch(themeModeProvider),
      locale: locale,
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
      builder: (context, child) {
        // Menus are placed within the view insets: a little side inset
        // keeps them off the screen edges, also when they open from an
        // icon at the edge. Layouts read only the bottom inset (the
        // keyboard), so nothing else moves.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            viewInsets: media.viewInsets.copyWith(
              left: media.viewInsets.left + AppSpacingTokens.sm,
              right: media.viewInsets.right + AppSpacingTokens.sm,
            ),
          ),
          // For the system navigation bar on every page: app bars only
          // style the status bar.
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: edgeToEdgeOverlayStyle(context),
            child: AppShortcutsScope(
              child: WatchedFoldersScope(
                child: DocumentsProviderScope(
                  child: FileLocationsScope(
                    child: CalendarRemindersScope(
                      child: AppLockGate(child: child!),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
