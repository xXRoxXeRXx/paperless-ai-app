import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/widgets/app_choice_list_item.dart';
import '../../../../core/widgets/app_list_group.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/app_switch_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../calendar/data/calendar_reminders.dart';
import '../../../calendar/presentation/calendar_reminders_controller.dart';

/// Reminders: on or off, and how many days before a Calendar date they
/// come. Shown only while connected to an Instance that looks for dates
/// and lets the API Key read them.
class ReminderSettings extends ConsumerWidget {
  const ReminderSettings({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final reminders = ref.read(calendarReminderProvider.notifier);
    if (!on) return reminders.disable();
    final messenger = ScaffoldMessenger.of(context);
    final text = AppLocalizations.of(context).reminderPermissionDenied;
    if (!await reminders.enable()) {
      showAppSnackBar(messenger, text);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionControllerProvider).value is Connected;
    final calendar = ref.watch(capabilitiesProvider).current?.calendar;
    if (!connected || calendar?.isAvailable != true) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(calendarReminderProvider).value;

    return AppListGroup(
      children: [
        AppSwitchListItem(
          leadingIcon: Icons.notifications_outlined,
          leadingIconTone: AppIconTone.primary,
          title: l10n.reminderSwitch,
          subtitle: l10n.reminderSwitchSubtitle,
          value: settings?.enabled ?? false,
          onChanged: settings == null
              ? null
              : (on) => _toggle(context, ref, on),
        ),
        if (settings != null && settings.enabled)
          AppChoiceListItem<int>(
            leadingIcon: Icons.schedule_outlined,
            leadingIconTone: AppIconTone.primary,
            title: l10n.reminderLeadLabel,
            tooltip: l10n.reminderLeadChange,
            choices: CalendarReminderSettings.leadDayChoices,
            label: l10n.reminderLeadDays,
            value: settings.leadDays,
            onSelected: ref
                .read(calendarReminderProvider.notifier)
                .selectLeadDays,
          ),
      ],
    );
  }
}
