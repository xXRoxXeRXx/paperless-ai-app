import 'package:flutter/material.dart';

/// Slot above the Document list for the search field, the semantic
/// toggle and the active filter chips. Empty until search arrives; it
/// changes the list only through `documentQueryProvider`.
class DocumentsSearchHeader extends StatelessWidget {
  const DocumentsSearchHeader({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
