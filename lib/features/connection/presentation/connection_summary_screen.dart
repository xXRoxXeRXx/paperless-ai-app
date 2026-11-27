import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'instance_details.dart';

/// Connection summary: the Instance, its archive mode, and what the API Key
/// may do (the [Capabilities]). The same details live in the Settings tab;
/// this screen serves the `/home/connection` route.
class ConnectionSummaryScreen extends StatelessWidget {
  const ConnectionSummaryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).connectionTitle)),
    body: const SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(AppSpacingTokens.lg),
        child: InstanceDetails(),
      ),
    ),
  );
}
