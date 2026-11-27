import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'instance_details.dart';

/// The connected Instance: its address, archive mode, version and user,
/// with a way to check again. Opened from the Instance row of Settings.
class InstanceScreen extends StatelessWidget {
  const InstanceScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(AppLocalizations.of(context).connectionInstance),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacingTokens.md,
          AppSpacingTokens.sm,
          AppSpacingTokens.md,
          AppSpacingTokens.lg,
        ),
        children: const [InstanceDetails()],
      ),
    ),
  );
}
