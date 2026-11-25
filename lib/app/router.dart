import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/start/presentation/start_screen.dart';

/// Route paths, kept in one place so features never hard-code locations.
abstract final class AppRoutes {
  static const start = '/';
}

/// The app's single router. Features register their routes here.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.start,
    routes: [
      GoRoute(
        path: AppRoutes.start,
        builder: (context, state) => const StartScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
