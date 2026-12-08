import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_info/app_version.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/share/share_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button_group.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

enum _LogFilter { all, errors }

/// Shows the locally recorded diagnostic logs (newest first) with a filter
/// and actions to copy, share or clear them. Reachable with and without a
/// connection.
class AppLogsScreen extends ConsumerStatefulWidget {
  const AppLogsScreen({super.key});

  @override
  ConsumerState<AppLogsScreen> createState() => _AppLogsScreenState();
}

class _AppLogsScreenState extends ConsumerState<AppLogsScreen> {
  var _filter = _LogFilter.all;

  String _buildExport(List<AppLogEntry> entries) {
    final appVersion = ref.read(appVersionProvider).value;
    final instanceVersion = ref
        .read(capabilitiesProvider)
        .current
        ?.instanceVersion;
    return formatAppLogsExport(
      entries: entries,
      appVersion: appVersion,
      instanceVersion: instanceVersion,
    );
  }

  Future<void> _copy(List<AppLogEntry> entries) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: _buildExport(entries)));
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.logsCopied)));
  }

  Future<void> _share(List<AppLogEntry> entries) async {
    final text = _buildExport(entries);
    await ref
        .read(shareServiceProvider)
        .share(
          SharedFile(
            bytes: Uint8List.fromList(utf8.encode(text)),
            name: 'paperless-ai-logs.txt',
            mimeType: 'text/plain',
          ),
        );
  }

  Future<void> _clear() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(appLogsProvider.notifier).clear();
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.logsCleared)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(appLogsProvider);
    final allEntries = state.value ?? const <AppLogEntry>[];
    final hasEntries = allEntries.isNotEmpty;
    final visible = [
      for (final entry in allEntries.reversed)
        if (_filter == _LogFilter.all || entry.level == AppLogLevel.error)
          entry,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.logsTitle),
        actions: [
          if (hasEntries) ...[
            AppIconButton(
              icon: Icons.copy_outlined,
              tooltip: l10n.logsCopy,
              onPressed: () => _copy(allEntries),
            ),
            AppIconButton(
              icon: Icons.share_outlined,
              tooltip: l10n.logsShare,
              onPressed: () => _share(allEntries),
            ),
            AppIconButton(
              icon: Icons.delete_outline,
              tooltip: l10n.logsClear,
              onPressed: _clear,
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: state.when(
          loading: () => const AppStateView.loading(),
          error: (_, _) => AppStateView.error(
            title: l10n.logsLoadFailedTitle,
            message: l10n.logsLoadFailedBody,
            actionLabel: l10n.tryAgain,
            onAction: () => ref.invalidate(appLogsProvider),
          ),
          data: (_) {
            if (!hasEntries) {
              return AppStateView(
                icon: Icons.receipt_long_outlined,
                title: l10n.logsEmptyTitle,
                message: l10n.logsEmptyBody,
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacingTokens.md,
                    AppSpacingTokens.sm,
                    AppSpacingTokens.md,
                    AppSpacingTokens.smd,
                  ),
                  child: AppButtonGroup<_LogFilter>(
                    options: [
                      AppButtonGroupOption(
                        value: _LogFilter.all,
                        label: l10n.logsFilterAll,
                      ),
                      AppButtonGroupOption(
                        value: _LogFilter.errors,
                        label: l10n.logsFilterErrors,
                      ),
                    ],
                    selected: _filter,
                    onChanged: (value) => setState(() => _filter = value),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? AppStateView(
                          icon: Icons.check_circle_outline,
                          title: l10n.logsNoErrorsTitle,
                          message: l10n.logsNoErrorsBody,
                        )
                      : ListView.builder(
                          padding: listPagePadding.copyWith(
                            top: AppSpacingTokens.xs,
                          ),
                          itemCount: visible.length,
                          itemBuilder: (context, index) => appListSegment(
                            index: index,
                            count: visible.length,
                            child: _LogEntryRow(entry: visible[index]),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LogEntryRow extends StatelessWidget {
  const _LogEntryRow({required this.entry});

  final AppLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final time = DateFormat.Hms(locale).format(entry.timestamp.toLocal());
    final (icon, tone) = switch (entry.level) {
      AppLogLevel.error => (Icons.error_outline, AppIconTone.error),
      AppLogLevel.warning => (
        Icons.warning_amber_outlined,
        AppIconTone.tertiary,
      ),
      AppLogLevel.info => (Icons.info_outline, AppIconTone.secondary),
    };
    return AppListItem(
      leading: AppListLeading.tonalIcon(icon, tone: tone),
      overline: entry.tag,
      trailing: AppListTrailing.text(time),
      title: entry.message,
      subtitle: entry.detail,
      monospaceSubtitle: entry.detail != null,
      subtitleMaxLines: 3,
    );
  }
}
