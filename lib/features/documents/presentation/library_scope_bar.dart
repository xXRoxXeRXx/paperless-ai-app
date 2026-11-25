import 'package:flutter/material.dart';

/// Slot above the Document list for choosing one Library or all readable
/// ones. Empty until Library browsing arrives; it must stay empty when
/// the Capabilities say the Instance has no Libraries, and changes the
/// list only through `documentQueryProvider` (`libraryId`).
class LibraryScopeBar extends StatelessWidget {
  const LibraryScopeBar({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
