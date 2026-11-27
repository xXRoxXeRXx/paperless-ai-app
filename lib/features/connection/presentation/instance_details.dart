import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'capabilities_state_view.dart';

/// The connected Instance and what it allows, as Ink cards: its address,
/// archive mode, Paperless-AI version and user, the status of every
/// Capability, its Libraries (Built-in Archive only), and a "check again"
/// action for after the key's permissions changed on the Instance.
///
/// The Instance does not tell when a key expires, so no expiry is shown.
class InstanceDetails extends ConsumerWidget {
  const InstanceDetails({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
    final state = ref.watch(capabilitiesProvider);
    // A failed check brings its own "check again" action.
    final failed = state.hasError && !state.isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CapabilitiesStateView(
          builder: (context, capabilities) =>
              _Details(url: url, capabilities: capabilities),
        ),
        if (!failed) ...[
          const SizedBox(height: AppSpacingTokens.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.capabilitiesCheckAgain,
              icon: Icons.refresh,
              style: AppButtonStyle.outlined,
              onPressed: state.isLoading
                  ? null
                  : () => ref.read(capabilitiesProvider.notifier).recheck(),
            ),
          ),
        ],
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.url, required this.capabilities});

  final String url;
  final Capabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = capabilities;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              AppListItem(
                leadingIcon: Icons.dns_outlined,
                title: l10n.connectionInstance,
                subtitle: url,
                monospaceSubtitle: true,
              ),
              AppListItem(
                leadingIcon: Icons.inventory_2_outlined,
                title: l10n.connectionArchiveMode,
                subtitle: archiveModeText(l10n, caps.archiveMode),
              ),
              AppListItem(
                leadingIcon: Icons.tag,
                title: l10n.connectionVersion,
                subtitle: caps.instanceVersion,
                monospaceSubtitle: true,
              ),
              if (caps.username case final username?)
                AppListItem(
                  leadingIcon: Icons.person_outline,
                  title: l10n.connectionUser,
                  subtitle: username,
                ),
            ],
          ),
        ),
        _CardHeading(l10n.connectionCapabilities),
        AppCard(
          padded: false,
          child: Column(
            children: [
              _AccessRow(
                label: l10n.capabilityRead,
                access: caps.canRead
                    ? Access.available
                    : Access.missingPermission,
              ),
              _AccessRow(label: l10n.homeArchiveChat, access: caps.archiveChat),
              _AccessRow(
                label: l10n.capabilityDocumentChat,
                access: caps.documentChat,
              ),
              _AccessRow(label: l10n.homeUpload, access: caps.upload),
            ],
          ),
        ),
        // Companion Mode has no Libraries: no Library controls at all.
        if (caps.hasLibraries) ...[
          _CardHeading(l10n.homeLibraries),
          AppCard(
            padded: false,
            child: Column(
              children: [
                if (caps.libraries.isEmpty)
                  AppListItem(
                    leadingIcon: Icons.folder_off_outlined,
                    title: l10n.homeLibrariesCount(0),
                  )
                else
                  for (final library in caps.libraries)
                    AppListItem(
                      leadingIcon: Icons.folder_outlined,
                      title: library.name,
                      subtitle: libraryRoleText(l10n, library.role),
                    ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A small muted label above a card within a group.
class _CardHeading extends StatelessWidget {
  const _CardHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      start: AppSpacingTokens.xs,
      top: AppSpacingTokens.md,
      bottom: AppSpacingTokens.sm,
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: context.ink.muted),
    ),
  );
}

class _AccessRow extends StatelessWidget {
  const _AccessRow({required this.label, required this.access});

  final String label;
  final Access access;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ink = context.ink;
    final allowed = access.isAvailable;
    return AppListItem(
      leadingIcon: allowed ? Icons.check_circle_outline : Icons.block,
      leadingIconColor: allowed ? ink.success : ink.danger,
      title: label,
      subtitle: accessStatusText(l10n, access),
    );
  }
}
