import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/water_reminders.dart';

/// Pick how often water reminders come and between which hours.
/// Every change is saved straight away and the reminders are rescheduled.
class WaterReminderSheet extends ConsumerWidget {
  const WaterReminderSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final notifier = ref.read(userProfileProvider.notifier);
    final interval = WaterReminders.nearestInterval(
      profile.waterIntervalMinutes,
    );
    final start = profile.wakingStartHour;
    final end = profile.wakingEndHour;
    final perDay = WaterReminders.perDay(
      intervalMinutes: interval,
      startHour: start,
      endHour: end,
    );

    Future<void> setWindow({int? newStart, int? newEnd}) async {
      final (s, e) = WaterReminders.normalizeWindow(
        start: newStart ?? start,
        end: newEnd ?? end,
        startChanged: newStart != null,
      );
      Haptics.selection();
      await notifier.updateProfile(
        profile.copyWith(wakingStartHour: s, wakingEndHour: e),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Water reminder times', style: text.headlineMedium),
            const SizedBox(height: Gap.xs),
            Text(
              '$perDay reminder${perDay == 1 ? '' : 's'} a day, from '
              '${WaterReminders.formatHour(start)} to '
              '${WaterReminders.formatHour(end)}. They stop for the day once '
              'you reach your water goal.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Water reminders'),
              value: profile.waterRemindersEnabled,
              onChanged: (v) async {
                Haptics.selection();
                if (v) await NotificationService.instance.requestPermissions();
                await notifier.updateProfile(
                  profile.copyWith(waterRemindersEnabled: v),
                );
              },
            ),
            const SizedBox(height: Gap.sm),
            Text('Remind me', style: text.labelLarge),
            const SizedBox(height: Gap.xs),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final m in WaterReminders.intervalOptions)
                  ChoiceChip(
                    label: Text(WaterReminders.formatInterval(m)),
                    selected: interval == m,
                    onSelected: (_) {
                      Haptics.selection();
                      notifier.updateProfile(
                        profile.copyWith(waterIntervalMinutes: m),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: Gap.md),
            HourStepper(
              label: 'First reminder',
              hour: start,
              color: fit.water,
              canDecrease: start > WaterReminders.firstHour,
              canIncrease:
                  start <
                  WaterReminders.lastHour - WaterReminders.minWindowHours,
              onChanged: (h) => setWindow(newStart: h),
            ),
            const SizedBox(height: Gap.sm),
            HourStepper(
              label: 'Last reminder before',
              hour: end,
              color: fit.water,
              canDecrease:
                  end >
                  WaterReminders.firstHour + WaterReminders.minWindowHours,
              canIncrease: end < WaterReminders.lastHour,
              onChanged: (h) => setWindow(newEnd: h),
            ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Icon(LucideIcons.info, size: 16, color: fit.accentText),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text(
                    'The evening summary follows your end time too.',
                    style: text.labelSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HourStepper extends StatelessWidget {
  const HourStepper({
    super.key,
    required this.label,
    required this.hour,
    required this.color,
    required this.canDecrease,
    required this.canIncrease,
    required this.onChanged,
  });

  final String label;
  final int hour;
  final Color color;
  final bool canDecrease;
  final bool canIncrease;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Row(
      children: [
        Expanded(child: Text(label, style: text.labelLarge)),
        IconButton.filledTonal(
          tooltip: '$label earlier',
          onPressed: canDecrease ? () => onChanged(hour - 1) : null,
          icon: const Icon(LucideIcons.minus, size: 18),
        ),
        SizedBox(
          width: 92,
          child: Text(
            WaterReminders.formatHour(hour),
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(color: color),
          ),
        ),
        IconButton.filledTonal(
          tooltip: '$label later',
          onPressed: canIncrease ? () => onChanged(hour + 1) : null,
          icon: const Icon(LucideIcons.plus, size: 18),
        ),
      ],
    );
  }
}
