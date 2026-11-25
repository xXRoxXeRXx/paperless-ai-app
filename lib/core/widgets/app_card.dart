import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Surface that groups related content. Feature code uses this wrapper,
/// never Material's [Card] directly.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padded = true});

  final Widget child;

  /// False for content that brings its own padding, such as list items.
  final bool padded;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: padded
        ? Padding(
            padding: const EdgeInsets.all(AppSpacingTokens.lg),
            child: child,
          )
        : child,
  );
}
