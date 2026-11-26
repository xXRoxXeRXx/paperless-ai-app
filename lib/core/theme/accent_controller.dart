import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences/preference_store.dart';
import 'ink_tokens.dart';

/// The user's accent preset. Defaults to [AppAccent.iris] and is kept for
/// the next app start, like the theme mode (see `theme_mode_controller`).
/// Read the current accent through [accentProvider]; change it with
/// `ref.read(accentControllerProvider.notifier).select(accent)`.
final accentControllerProvider =
    AsyncNotifierProvider<EnumPreference<AppAccent>, AppAccent>(
      () => EnumPreference(
        key: 'accent',
        values: AppAccent.values,
        fallback: AppAccent.iris,
      ),
    );

/// The accent to show: the user's choice, or Iris while it loads.
final accentProvider = Provider<AppAccent>(
  (ref) => ref.watch(accentControllerProvider).value ?? AppAccent.iris,
);
