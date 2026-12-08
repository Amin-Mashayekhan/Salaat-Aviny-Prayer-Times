import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:owghat_lib/l10n/gen/app_localizations.dart';
import 'package:owghat_lib/src/features/prayer_times/application/prayer_labels.dart';
import 'package:owghat_lib/src/features/settings/application/formatter_provider.dart';
import 'package:owghat_lib/src/features/settings/application/settings_actions.dart';
import 'package:owghat_lib/src/features/settings/application/settings_controller.dart';
import 'package:owghat_lib/src/features/settings/domain/app_settings.dart';
import 'package:owghat_lib/src/features/settings/presentation/setting_widgets.dart';
import 'package:prayer_core/prayer_core.dart';

/// Section 4: minutes before each azan, and before the alerts of sunrise,
/// sunset and Islamic midnight (0 = off), and the soft chime.
class RemindersSection extends ConsumerWidget {
  /// Creates the section.
  const RemindersSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final reminders = ref.watch(settingsProvider.select((s) => s.reminders));
    final controller = ref.read(settingsProvider.notifier);
    final fmt = ref.watch(formatterProvider);

    // One row: the lead time before a prayer, or before one of the three
    // times that have an alert.
    Widget row(Prayer time) {
      final minutes = reminders.minutesFor(time);
      final title = l10n.settingsRemTitle(time.label(l10n));
      final String summary;
      if (minutes == 0) {
        summary = l10n.settingsOff;
      } else if (time.hasAzan) {
        summary = l10n.settingsRemSummary(fmt.formatNumber(minutes));
      } else {
        summary = l10n.settingsRemSummaryAlert(fmt.formatNumber(minutes));
      }
      return SettingRow(
        key: Key('set-reminder-row-${time.name}'),
        title: title,
        description: summary,
        control: IntStepper(
          keyPrefix: 'set-reminder-${time.name}',
          semanticsLabel: title,
          value: minutes,
          min: 0,
          max: ReminderSettings.maxMinutes,
          format: fmt.formatNumber,
          onChanged: (value) => controller.setReminderMinutes(time, value),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          description: l10n.settingsRemHelp(
            fmt.formatNumber(ReminderSettings.maxMinutes),
          ),
          children: [
            for (final prayer in AzanSettings.azanPrayers) row(prayer),
            InfoNote(l10n.settingsRemIndependent),
          ],
        ),
        SettingsGroup(
          key: const Key('set-reminder-alerts'),
          title: l10n.settingsAlertsTitle,
          children: [
            for (final time in AzanSettings.alertTimes) row(time),
            InfoNote(l10n.settingsRemAlertNote),
          ],
        ),
        SettingsGroup(
          children: [
            SwitchRow(
              key: const Key('set-reminder-chime'),
              title: l10n.settingsRemChime,
              description: l10n.settingsRemChimeHelp,
              value: reminders.chime,
              onChanged: (value) => controller.setReminderChime(enabled: value),
            ),
            SettingRow(
              title: l10n.settingsRemChimeTest,
              control: OutlinedButton.icon(
                key: const Key('set-reminder-chime-test'),
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(l10n.settingsRemChimeTest),
                onPressed: () => ref.read(settingsActionsProvider).playChime(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
