import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/connection/connection_controller.dart';
import '../features/accounts/presentation/accounts_screen.dart';
import '../features/calendar/presentation/calendar_screen.dart';
import '../features/chat/presentation/archive_chat_screen.dart';
import '../features/chat/presentation/chat_history_screen.dart';
import '../features/chat/presentation/document_chat_screen.dart';
import '../features/connect/presentation/connect_screen.dart';
import '../features/connection/presentation/instance_screen.dart';
import '../features/documents/data/document_passage.dart';
import '../features/documents/presentation/document_detail_screen.dart';
import '../features/documents/presentation/document_pages_editor_screen.dart';
import '../features/documents/presentation/documents_screen.dart';
import '../features/documents/presentation/share_links_overview_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/metadata/presentation/metadata_screen.dart';
import '../features/settings/presentation/app_logs_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/shell/presentation/app_shell.dart';
import '../features/start/presentation/start_screen.dart';
import '../features/trash/presentation/trash_screen.dart';
import '../features/upload/presentation/upload_screen.dart';
import 'launch_runner.dart';

/// Route paths, kept in one place so features never hard-code locations.
abstract final class AppRoutes {
  /// Shown while the stored credentials are read on app start.
  static const loading = '/loading';
  static const start = '/';
  static const connect = '/connect';
  static const home = '/home';

  /// The connected Instance: address, archive mode, version, user.
  /// Opened from Settings.
  static const instance = '/home/instance';

  /// The Accounts on the device, to switch between them or add one.
  /// Opened from the Overview's user avatar.
  static const accounts = '/home/accounts';

  /// Signing in to add another Account, from the Accounts page.
  static const addAccount = '/home/accounts/add';

  /// The Document list.
  static const documents = '/home/documents';

  /// One Document.
  static String documentDetail(int id) => '$documents/$id';

  /// The Document Chat about one Document.
  static String documentChat(int id) => '${documentDetail(id)}/chat';

  /// Edit pages of one Document: turn, remove and reorder its pages.
  static String documentPages(int id) => '${documentDetail(id)}/pages';

  /// The Archive Chat.
  static const archiveChat = '/home/chat';

  /// The past Archive Chats and Document Chats kept on the device. Not
  /// below the Archive Chat, so it opens also while that is unavailable.
  static const chatHistory = '/home/chats';

  /// The Archive Chat opened from [chatHistory] on a page of its own, where
  /// there is no Chat tab (Paperless-ngx with AI off).
  static const savedArchiveChat = '/home/saved-archive-chat';

  /// The Calendar: dates found in Documents.
  static const calendar = '/home/calendar';

  /// The upload form. Open it through `uploadEntryProvider`, which also
  /// hands it the files.
  static const upload = '/home/upload';

  /// Tags, correspondents and document types management, opened from the
  /// navigation menu (Paperless-AI).
  static const metadata = '/home/metadata';

  /// The same management as the Metadata tab (Paperless-ngx).
  static const metadataTab = '/home/metadata-tab';

  /// Soft-deleted Documents in the Instance's Trash (Built-in Archive).
  static const trash = '/home/trash';

  /// App-wide overview of Share Links across all writable Libraries,
  /// opened from the navigation menu (Paperless-AI).
  static const shareLinks = '/home/share-links';

  /// The same overview as the Share links tab (Paperless-ngx).
  static const shareLinksTab = '/home/share-links-tab';

  /// Settings. Reachable with and without a connection (from the Accounts
  /// page while connected, or the app bar button while disconnected).
  static const settings = '/settings';

  /// Local diagnostic logs. Reachable from Settings with and without a
  /// connection.
  static const logs = '/settings/logs';

  /// Routes reachable with and without a connection.
  static const anyConnection = {settings, logs};

  /// Routes reachable without a connection.
  static const disconnected = {start, connect};
}

/// The App Shell's tabs, in the order of the navigation bar. Each tab is
/// the shell route's branch at its [index].
enum ShellTab {
  overview,
  documents,
  chat,
  calendar,

  /// Paperless-ngx only, in place of Chat and Calendar.
  metadata,

  /// Paperless-ngx only, in place of Chat and Calendar.
  shareLinks;

  /// The tab of the shell branch at [index].
  static ShellTab at(int index) => values[index];
}

/// The app's single router. Features register their routes here.
///
/// Routing follows the connection: without stored credentials the app opens
/// on the start screen; with them, on home. Disconnecting returns to start.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(connectionControllerProvider, (_, _) => refresh.value++);

  // Pages opened from a tab are pushed here, above the App Shell.
  final rootKey = GlobalKey<NavigatorState>();

  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: AppRoutes.loading,
    refreshListenable: refresh,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final connection = ref.read(connectionControllerProvider);
      if (!connection.hasValue && !connection.hasError) {
        return location == AppRoutes.loading ? null : AppRoutes.loading;
      }
      if (AppRoutes.anyConnection.contains(location)) return null;
      final connected = connection.value is Connected;
      if (connected) {
        final onPublicRoute =
            location == AppRoutes.loading ||
            AppRoutes.disconnected.contains(location);
        return onPublicRoute ? AppRoutes.home : null;
      }
      return AppRoutes.disconnected.contains(location) ? null : AppRoutes.start;
    },
    routes: [
      GoRoute(
        path: AppRoutes.loading,
        builder: (context, state) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(
        path: AppRoutes.start,
        builder: (context, state) => const StartScreen(),
      ),
      GoRoute(
        path: AppRoutes.connect,
        builder: (context, state) => const ConnectScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'logs',
            builder: (context, state) => const AppLogsScreen(),
          ),
        ],
      ),
      // The connected App Shell. Each branch is one tab with its own
      // navigation stack; pages opened from a tab (Document Detail,
      // Document Chat, past chats, upload, ...) cover the whole shell.
      StatefulShellRoute.indexedStack(
        // Shortcuts open their target from here, once the shell is up.
        builder: (context, state, navigationShell) =>
            LaunchRunner(child: AppShell(navigationShell: navigationShell)),
        // One branch per tab, in the tabs' order, so a branch's index is
        // its tab's.
        branches: [
          for (final tab in ShellTab.values)
            switch (tab) {
              ShellTab.overview => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.home,
                    builder: (context, state) => const HomeScreen(),
                    routes: [
                      GoRoute(
                        path: 'instance',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const InstanceScreen(),
                      ),
                      GoRoute(
                        path: 'accounts',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const AccountsScreen(),
                        routes: [
                          GoRoute(
                            path: 'add',
                            parentNavigatorKey: rootKey,
                            builder: (context, state) =>
                                const ConnectScreen(addingAccount: true),
                          ),
                        ],
                      ),
                      GoRoute(
                        path: 'saved-archive-chat',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const ArchiveChatScreen(),
                      ),
                      GoRoute(
                        path: 'chats',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const ChatHistoryScreen(),
                      ),
                      GoRoute(
                        path: 'upload',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const UploadScreen(),
                      ),
                      GoRoute(
                        path: 'metadata',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const MetadataScreen(),
                      ),
                      GoRoute(
                        path: 'trash',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) => const TrashScreen(),
                      ),
                      GoRoute(
                        path: 'share-links',
                        parentNavigatorKey: rootKey,
                        builder: (context, state) =>
                            const ShareLinksOverviewScreen(),
                      ),
                    ],
                  ),
                ],
              ),
              ShellTab.documents => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.documents,
                    builder: (context, state) => const DocumentsScreen(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: rootKey,
                        // A malformed id is no Document: back to the list.
                        redirect: (context, state) => _documentId(state) == null
                            ? AppRoutes.documents
                            : null,
                        builder: (context, state) => DocumentDetailScreen(
                          documentId: _documentId(state)!,
                          passage: state.extra is DocumentPassage
                              ? state.extra as DocumentPassage
                              : null,
                        ),
                        routes: [
                          GoRoute(
                            path: 'chat',
                            parentNavigatorKey: rootKey,
                            builder: (context, state) => DocumentChatScreen(
                              documentId: _documentId(state)!,
                            ),
                          ),
                          GoRoute(
                            path: 'pages',
                            parentNavigatorKey: rootKey,
                            builder: (context, state) =>
                                DocumentPagesEditorScreen(
                                  documentId: _documentId(state)!,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              ShellTab.chat => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.archiveChat,
                    builder: (context, state) => const ArchiveChatScreen(),
                  ),
                ],
              ),
              ShellTab.calendar => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.calendar,
                    builder: (context, state) => const CalendarScreen(),
                  ),
                ],
              ),
              ShellTab.metadata => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.metadataTab,
                    builder: (context, state) =>
                        const MetadataScreen(asTab: true),
                  ),
                ],
              ),
              ShellTab.shareLinks => StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.shareLinksTab,
                    builder: (context, state) =>
                        const ShareLinksOverviewScreen(asTab: true),
                  ),
                ],
              ),
            },
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// The Document id in the path of [state]; null when it is not one.
int? _documentId(GoRouterState state) {
  final id = int.tryParse(state.pathParameters['id'] ?? '');
  return id == null || id < 0 ? null : id;
}
