import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/ble_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/water_reminders.dart';
import '../shell/permissions_sheet.dart';
import 'connected_devices_sheet.dart';
import 'health_report_sheet.dart';
import 'usda_key_dialog.dart';
import 'water_reminder_sheet.dart';

String get healthName =>
    !kIsWeb && Platform.isIOS ? 'Apple Health' : 'Health Connect';

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: Gap.xxs),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Step goal and haptics.
class GoalsSettingsCard extends ConsumerWidget {
  const GoalsSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final numFmt = NumberFormat.decimalPattern();
    return _SectionCard(
      title: 'Goals',
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Daily step goal'),
            Text(
              '${numFmt.format(profile.dailyStepGoal)} steps',
              style: text.labelLarge?.copyWith(color: fit.steps),
            ),
          ],
        ),
        Slider(
          value: profile.dailyStepGoal.toDouble(),
          min: 3000,
          max: 20000,
          divisions: 17,
          label: numFmt.format(profile.dailyStepGoal),
          onChanged: (v) => ref
              .read(userProfileProvider.notifier)
              .updateProfile(profile.copyWith(dailyStepGoal: v.round())),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Haptic feedback'),
          subtitle: const Text('A small vibration on important buttons'),
          value: ref.watch(hapticsEnabledProvider),
          onChanged: (v) => ref.read(hapticsEnabledProvider.notifier).set(v),
        ),
      ],
    );
  }
}

/// Water, move, weekly check-in and daily summary, all normal notifications.
class RemindersSettingsCard extends ConsumerWidget {
  const RemindersSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    Future<void> update(UserProfile next, {bool turningOn = false}) async {
      if (turningOn) await NotificationService.instance.requestPermissions();
      await ref.read(userProfileProvider.notifier).updateProfile(next);
    }

    return _SectionCard(
      title: 'Reminders',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Water'),
          subtitle: Text(
            profile.waterRemindersEnabled
                ? '${WaterReminders.formatInterval(profile.waterIntervalMinutes)}, '
                      '${WaterReminders.formatHour(profile.wakingStartHour)} to '
                      '${WaterReminders.formatHour(profile.wakingEndHour)}'
                : 'Off',
          ),
          value: profile.waterRemindersEnabled,
          onChanged: (v) =>
              update(profile.copyWith(waterRemindersEnabled: v), turningOn: v),
        ),
        if (profile.waterRemindersEnabled)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.clock, color: fit.water),
            title: const Text('Water reminder times'),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => const WaterReminderSheet(),
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Move'),
          subtitle: Text(
            'After ${profile.idleAlertMinutes} min of sitting, in waking hours',
          ),
          value: profile.idleAlertsEnabled,
          onChanged: (v) =>
              update(profile.copyWith(idleAlertsEnabled: v), turningOn: v),
        ),
        if (profile.idleAlertsEnabled)
          Slider(
            value: profile.idleAlertMinutes.toDouble(),
            min: 45,
            max: 60,
            divisions: 3,
            label: '${profile.idleAlertMinutes} min',
            onChanged: (v) =>
                update(profile.copyWith(idleAlertMinutes: v.round())),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Weekly check-in'),
          subtitle: const Text('Sunday 9 AM: log weight and waist'),
          value: profile.measurementReminderEnabled,
          onChanged: (v) => update(
            profile.copyWith(measurementReminderEnabled: v),
            turningOn: v,
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Daily summary'),
          subtitle: const Text('10 PM: steps, water, food and workout'),
          value: profile.dailySummaryEnabled,
          onChanged: (v) =>
              update(profile.copyWith(dailySummaryEnabled: v), turningOn: v),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.bellRing, color: fit.accentText),
          title: const Text('Reminders not arriving?'),
          subtitle: const Text('Check notifications, exact time and battery'),
          trailing: const Icon(LucideIcons.chevronRight, size: 18),
          onTap: () => showPermissionsSheet(context),
        ),
      ],
    );
  }
}

/// Health Connect / Apple Health, Bluetooth devices and the USDA key.
class ConnectionsSettingsCard extends ConsumerWidget {
  const ConnectionsSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final healthOn = ref.watch(watchDataEnabledProvider);
    final btOn = ref.watch(bluetoothEnabledProvider);
    final synced = ref.watch(activityProvider.select((a) => a.healthSyncedAt));
    final ble = ref.watch(bleDevicesProvider);
    final loc = MaterialLocalizations.of(context);

    Future<void> sync() async {
      final ok = await ref.read(activityProvider.notifier).syncWithHealth();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Synced from $healthName'
                  : '$healthName is not available or not allowed',
            ),
          ),
        );
    }

    final devices = <String>[
      if (ble.heartRate.isConnected) 'Heart rate: ${ble.heartRate.deviceName}',
      if (ble.scale.isConnected) 'Scale: ${ble.scale.deviceName}',
    ];

    return _SectionCard(
      title: 'Watch and devices',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(LucideIcons.watch, color: fit.water),
          title: Text(healthName),
          subtitle: const Text(
            'Steps, sleep, heart rate and distance from your watch or band '
            'app (read-only)',
          ),
          value: healthOn,
          onChanged: (v) async {
            await ref.read(watchDataEnabledProvider.notifier).set(v);
            if (v) await sync();
          },
        ),
        if (healthOn) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.refreshCw, color: fit.water),
            title: const Text('Sync now'),
            subtitle: Text(
              synced == null
                  ? 'Not synced yet'
                  : 'Last checked ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(synced))} '
                        '(every 5 min while open)',
            ),
            onTap: sync,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.listChecks, color: fit.water),
            title: Text('What $healthName shares'),
            subtitle: const Text('See what your watch app really sends'),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => showHealthReportSheet(context),
          ),
        ],
        const Divider(height: Gap.sm),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(
            btOn ? LucideIcons.bluetooth : LucideIcons.bluetoothOff,
            color: colors.primary,
          ),
          title: const Text('Bluetooth devices'),
          subtitle: Text(
            btOn
                ? (devices.isEmpty
                      ? 'Heart rate strap or smart scale'
                      : devices.join(' · '))
                : 'Off',
          ),
          value: btOn,
          onChanged: (v) => ref.read(bluetoothEnabledProvider.notifier).set(v),
        ),
        if (btOn)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              LucideIcons.bluetoothSearching,
              color: colors.primary,
            ),
            title: const Text('Pair a device'),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => showConnectedDevicesSheet(context),
          ),
        const Divider(height: Gap.sm),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.database, color: fit.steps),
          title: const Text('USDA food database'),
          subtitle: Text(
            ref.watch(usdaApiKeyProvider).isEmpty
                ? 'Off. Add a free key to search more foods'
                : 'On. Online food search also checks USDA',
          ),
          trailing: const Icon(LucideIcons.chevronRight, size: 18),
          onTap: () => showUsdaKeyDialog(context, ref),
        ),
      ],
    );
  }
}
