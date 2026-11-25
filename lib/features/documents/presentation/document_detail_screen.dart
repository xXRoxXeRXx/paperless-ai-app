import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';

/// One Document: metadata and file viewer. A placeholder until the
/// detail view arrives; the route and navigation are already in place.
class DocumentDetailScreen extends StatelessWidget {
  const DocumentDetailScreen({super.key, required this.documentId});

  final int documentId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.documentsTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          child: Text(
            l10n.documentsDetailComingLater,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
