import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/clock/now.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/session_info.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/date_format.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../file_locations/data/file_locations.dart';

/// The connected account and Instance: account header, signing out, Instance
/// details (address, the names of its Proxy Headers, Instance Type with
/// archive mode, version), detected
/// Capabilities, and a "check again" action. Opened from the active Account
/// row of Accounts.
///
/// The Instance does not tell when a key expires, so no expiry is shown.
class InstanceScreen extends ConsumerWidget {
  const InstanceScreen({super.key});

  static const _tone = AppIconTone.secondary;

  String _accessText(AppLocalizations l10n, Access access) => switch (access) {
    Access.available => l10n.capabilityAvailable,
    Access.disabledOnInstance => l10n.capabilityDisabledOnInstance,
    Access.missingPermission => l10n.capabilityMissingPermission,
    Access.noWritableLibrary => l10n.capabilityNoWritableLibrary,
    Access.unsupportedByInstanceType => unsupportedByInstanceTypeText(l10n),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
    final credentials = ref.watch(connectedCredentialsProvider);
    final proxyHeaderNames =
        credentials?.proxyHeaders.names ?? const <String>[];
    final clientCertificate = credentials?.clientCertificate;
    final now = ref.watch(nowProvider)();
    final state = ref.watch(capabilitiesProvider);
    final failed = state.detectionFailed;
    final caps = state.current;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.connectionInstance)),
      body: SafeArea(
        child: ListView(
          padding: listPagePadding.copyWith(
            top: AppSpacingTokens.sm,
            bottom: AppSpacingTokens.lg,
          ),
          children: [
            if (caps?.user case final user?) ...[
              _AccountHeader(user: user),
              const SizedBox(height: AppSpacingTokens.lg),
            ],
            const AppSegmentedList(children: [_SignOutRow()]),
            const SizedBox(height: AppSpacingTokens.lg),
            AppSegmentedList(
              children: [
                AppListItem(
                  leading: const AppListLeading.tonalIcon(
                    Icons.dns_outlined,
                    tone: _tone,
                  ),
                  title: l10n.connectionInstance,
                  subtitle: url,
                ),
                if (url.startsWith('http://'))
                  AppListItem(
                    leading: const AppListLeading.tonalIcon(
                      Icons.lock_open_outlined,
                      tone: _tone,
                    ),
                    title: l10n.connectionUnencrypted,
                    subtitle: l10n.connectionUnencryptedHelp,
                  ),
                if (proxyHeaderNames.isNotEmpty)
                  AppListItem(
                    leading: const AppListLeading.tonalIcon(
                      Icons.vpn_key_outlined,
                      tone: _tone,
                    ),
                    title: l10n.connectProxyHeaders,
                    subtitle: proxyHeaderNames.join(', '),
                  ),
                if (clientCertificate != null)
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.badge_outlined,
                      tone: clientCertificate.isExpiredAt(now)
                          ? AppIconTone.error
                          : _tone,
                    ),
                    title: l10n.connectClientCertificate,
                    subtitle:
                        '${clientCertificate.subject} · '
                        '${clientCertificateValidity(context, clientCertificate, now)}',
                  ),
                if (failed)
                  AppListItem(
                    leading: const AppListLeading.tonalIcon(
                      Icons.error_outline,
                      tone: AppIconTone.error,
                    ),
                    title: l10n.capabilitiesCheckFailed,
                    subtitle: errorText(l10n, state.error),
                  )
                else if (caps != null) ...[
                  AppListItem(
                    leading: const AppListLeading.tonalIcon(
                      Icons.inventory_2_outlined,
                      tone: _tone,
                    ),
                    title: l10n.connectInstanceTypeLabel,
                    subtitle: instanceKindText(
                      l10n,
                      caps.instanceType,
                      archiveMode: caps.archiveMode,
                    ),
                  ),
                  if (caps.instanceVersion case final version?)
                    AppListItem(
                      leading: const AppListLeading.tonalIcon(
                        Icons.tag,
                        tone: _tone,
                      ),
                      title: l10n.connectionVersion,
                      subtitle: version,
                    ),
                ] else if (state.detecting)
                  AppListItem(
                    leading: const AppListLeading.tonalIcon(
                      Icons.hourglass_empty,
                      tone: _tone,
                    ),
                    title: l10n.homeCapabilitiesChecking,
                  ),
              ],
            ),
            if (caps != null) ...[
              const SizedBox(height: AppSpacingTokens.lg),
              AppSegmentedList(
                children: [
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.forum_outlined,
                      tone: caps.archiveChat.isAvailable
                          ? AppIconTone.primary
                          : _tone,
                    ),
                    title: l10n.homeArchiveChat,
                    subtitle: _accessText(l10n, caps.archiveChat),
                  ),
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.chat_bubble_outline,
                      tone: caps.documentChat.isAvailable
                          ? AppIconTone.primary
                          : _tone,
                    ),
                    title: l10n.chatDocumentTitle,
                    subtitle: _accessText(l10n, caps.documentChat),
                  ),
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.upload_file_outlined,
                      tone: caps.upload.isAvailable
                          ? AppIconTone.primary
                          : _tone,
                    ),
                    title: l10n.uploadTitle,
                    subtitle: _accessText(l10n, caps.upload),
                  ),
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.calendar_month_outlined,
                      tone: caps.calendar.isAvailable
                          ? AppIconTone.primary
                          : _tone,
                    ),
                    title: l10n.calendarTitle,
                    subtitle: _accessText(l10n, caps.calendar),
                  ),
                  AppListItem(
                    leading: AppListLeading.tonalIcon(
                      Icons.delete_outline,
                      tone: caps.canDelete ? AppIconTone.primary : _tone,
                    ),
                    title: l10n.detailDelete,
                    subtitle: caps.canDelete
                        ? l10n.capabilityAvailable
                        : l10n.capabilityMissingPermission,
                  ),
                  if (caps.hasLibraries)
                    AppListItem(
                      leading: AppListLeading.tonalIcon(
                        Icons.library_books_outlined,
                        tone: caps.libraries.isNotEmpty
                            ? AppIconTone.primary
                            : _tone,
                      ),
                      title: l10n.connectionLibraries,
                      subtitle: caps.libraries.isEmpty
                          ? l10n.connectionLibrariesNone
                          : caps.libraries.map((l) => l.name).join(', '),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacingTokens.lg),
            AppSegmentedList(
              children: [
                AppListItem(
                  leading: const AppListLeading.tonalIcon(
                    Icons.refresh,
                    tone: _tone,
                  ),
                  title: l10n.capabilitiesCheckAgain,
                  enabled: !state.detecting,
                  onTap: () =>
                      ref.read(capabilitiesProvider.notifier).recheck(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Signing out of the active Account, after a confirmation: wipes its
/// credentials and data from the device and continues with the next
/// Account, or, after the last one, also wipes the local logs and returns
/// to the start screen.
class _SignOutRow extends StatelessWidget {
  const _SignOutRow();

  Future<void> _confirmSignOut(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.of(context);
    // Signing out may replace this screen before it ends: read through the
    // container, which outlives it.
    final container = ProviderScope.containerOf(context, listen: false);
    final credentials = container.read(connectedCredentialsProvider);
    // A pasted Paperless-AI API Key is not revoked: say where to do that.
    final keepsPastedKey = credentials?.keepsPastedKey ?? false;
    final waiting = await container.read(fileLocationsWaitingProvider)();
    if (!context.mounted) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.disconnectConfirmTitle,
      body: [
        if (waiting > 0) l10n.fileLocationsWaiting(waiting),
        keepsPastedKey
            ? l10n.disconnectConfirmBodyPastedKey
            : l10n.disconnectConfirmBody,
      ].join('\n\n'),
      confirmLabel: l10n.disconnectButton,
    );
    if (!confirmed) return;
    await container.read(connectionControllerProvider.notifier).disconnect();
    // The next Account on the device continues, if there is one.
    final stillConnected =
        container.read(connectionControllerProvider).value is Connected;
    router.go(stillConnected ? AppRoutes.home : AppRoutes.start);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppListItem(
      leading: const AppListLeading.tonalIcon(
        Icons.logout,
        tone: AppIconTone.error,
      ),
      title: l10n.disconnectButton,
      subtitle: l10n.disconnectSubtitle,
      onTap: () => _confirmSignOut(context),
    );
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.user});

  final SessionUser user;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roleLabel = switch (user.role) {
      UserRole.admin => l10n.connectionRoleAdmin,
      UserRole.member => l10n.connectionRoleMember,
      null => null,
    };
    final showHandle =
        user.displayName != null && user.displayName != user.username;

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacingTokens.md),
        child: Row(
          children: [
            const UserAvatarCircle(size: AppSizeTokens.fab),
            const SizedBox(width: AppSpacingTokens.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    user.displayName ?? user.username,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: AppTypeTokens.emphasis,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showHandle) ...[
                    const SizedBox(height: AppSpacingTokens.xxs),
                    Text(
                      '@${user.username}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (roleLabel != null) ...[
                    const SizedBox(height: AppSpacingTokens.xs),
                    Text(
                      roleLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
