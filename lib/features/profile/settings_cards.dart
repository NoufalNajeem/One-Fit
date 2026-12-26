import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/ble_provider.dart';
import '../../core/providers/cloud_provider.dart';
import '../../core/models/cycle_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/water_reminders.dart';
import '../auth/auth_screen.dart';
import '../cycle/cycle_screen.dart';
import '../cycle/cycle_setup_sheet.dart';
import '../shell/permissions_sheet.dart';
import 'connected_devices_sheet.dart';
import 'health_report_sheet.dart';

import 'water_reminder_sheet.dart';
import '../../core/widgets/undo_snack_bar.dart';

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

/// Health Connect / Apple Health and Bluetooth devices. USDA food search
/// uses the key built into the app, so there is nothing to set here.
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
          fitSnackBar(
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
      ],
    );
  }
}

/// Menstrual cycle tracking: on or off for anyone, reminders (1 to 7 days
/// ahead) and the discreet lock-screen text.
class CycleSettingsCard extends ConsumerWidget {
  const CycleSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cycleProvider);
    final s = state.settings;
    final n = ref.read(cycleProvider.notifier);
    final fit = context.fit;
    final text = context.text;
    final days = s.daysBefore;
    return _SectionCard(
      title: 'Menstrual cycle',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(LucideIcons.calendarHeart, color: fit.accentText),
          title: const Text('Cycle tracking'),
          subtitle: Text(
            ref.watch(cloudProvider.select((c) => c.signedIn))
                ? 'Phases, period predictions, relief hub. Backed up privately'
                : 'Phases, period predictions, relief hub. On this phone only',
          ),
          value: s.enabled,
          onChanged: (on) async {
            if (on && !state.hasData) {
              await showCycleSetupSheet(context);
            } else {
              await n.setEnabled(on);
            }
          },
        ),
        if (s.enabled) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.circleDot, color: fit.accentText),
            title: const Text('Open cycle tracker'),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => showCycleScreen(context),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(LucideIcons.bellRing, color: fit.water),
            title: Text('Reminder $days ${days == 1 ? 'day' : 'days'} before'),
            value: s.notifyBefore,
            onChanged: (v) => n.updateSettings(s.copyWith(notifyBefore: v)),
          ),
          if (s.notifyBefore)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Row(
                children: [
                  Expanded(child: Text('Remind me', style: text.labelLarge)),
                  IconButton.filledTonal(
                    tooltip: 'Fewer days before',
                    onPressed: days > CycleSettings.minDaysBefore
                        ? () =>
                              n.updateSettings(s.copyWith(daysBefore: days - 1))
                        : null,
                    icon: const Icon(LucideIcons.minus, size: 18),
                  ),
                  SizedBox(
                    width: 110,
                    child: Text(
                      days == 1 ? '1 day before' : '$days days before',
                      textAlign: TextAlign.center,
                      style: text.titleSmall?.copyWith(color: fit.accentText),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'More days before',
                    onPressed: days < CycleSettings.maxDaysBefore
                        ? () =>
                              n.updateSettings(s.copyWith(daysBefore: days + 1))
                        : null,
                    icon: const Icon(LucideIcons.plus, size: 18),
                  ),
                ],
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(LucideIcons.bell, color: fit.water),
            title: const Text('Reminder on the expected day'),
            value: s.notifyExpected,
            onChanged: (v) => n.updateSettings(s.copyWith(notifyExpected: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(LucideIcons.eyeOff, color: fit.water),
            title: const Text('Discreet notifications'),
            subtitle: Text(
              s.discreet
                  ? 'Lock screen shows only "${s.discreetTitle}"'
                  : 'Lock screen says when your period is expected',
            ),
            value: s.discreet,
            onChanged: (v) => n.updateSettings(s.copyWith(discreet: v)),
          ),
          if (s.discreet)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(LucideIcons.messageSquareText, color: fit.water),
              title: const Text('Your own message'),
              subtitle: Text(
                s.discreetText.isEmpty
                    ? 'Optional. Write what the notification says'
                    : '"${s.discreetText}"',
              ),
              trailing: const Icon(LucideIcons.pencil, size: 18),
              onTap: () => _editDiscreetText(context, ref, s),
            ),
        ],
      ],
    );
  }
}

/// Lets the person write the discreet notification's text.
Future<void> _editDiscreetText(
  BuildContext context,
  WidgetRef ref,
  CycleSettings s,
) async {
  final controller = TextEditingController(text: s.discreetText);
  final result = await showDialog<String>(
    context: context,
    builder: (dlg) => AlertDialog(
      title: const Text('Your own message'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shown on the lock screen instead of "${CycleSettings.defaultDiscreetText}". Keep it private, for example "Self care reminder".',
            style: dlg.text.bodyMedium,
          ),
          const SizedBox(height: Gap.sm),
          TextField(
            controller: controller,
            autofocus: true,
            maxLength: CycleSettings.maxDiscreetLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notification text'),
            onSubmitted: (v) => Navigator.of(dlg).pop(v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dlg).pop(''),
          child: const Text('Use default'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dlg).pop(controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (result == null) return;
  await ref
      .read(cycleProvider.notifier)
      .updateSettings(s.copyWith(discreetText: result));
}

/// "Backed up 5 min ago" style text for the account card. Pure.
String lastSyncLabel(DateTime? at, DateTime now) {
  if (at == null) return 'Not backed up yet';
  final d = now.difference(at.toLocal());
  if (d.inMinutes < 1) return 'Backed up just now';
  if (d.inMinutes < 60) return 'Backed up ${d.inMinutes} min ago';
  if (d.inHours < 24) return 'Backed up ${d.inHours} h ago';
  return 'Backed up on ${DateFormat('d MMM').format(at.toLocal())}';
}

/// Account and cloud backup. Hidden in builds without cloud backup.
class AccountSettingsCard extends ConsumerWidget {
  const AccountSettingsCard({super.key});

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(
              action,
              style: danger ? TextStyle(color: dlg.colors.error) : null,
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(cloudEnabledProvider)) return const SizedBox.shrink();
    final cloud = ref.watch(cloudProvider);
    final n = ref.read(cloudProvider.notifier);
    final colors = context.colors;
    final fit = context.fit;
    if (!cloud.signedIn) {
      return _SectionCard(
        title: 'Account',
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.cloudOff, color: colors.onSurfaceVariant),
            title: const Text('Back up your data'),
            subtitle: const Text(
              'Sign in to keep your logs safe and use them on any phone. '
              'Right now everything is on this phone only.',
            ),
          ),
          const SizedBox(height: Gap.xs),
          FilledButton.icon(
            onPressed: () => showAuthPage(context),
            icon: const Icon(LucideIcons.logIn),
            label: const Text('Sign in or create account'),
          ),
        ],
      );
    }
    final syncing = cloud.status == CloudStatus.syncing;
    final status = syncing
        ? 'Backing up...'
        : cloud.status == CloudStatus.error
        ? (cloud.error ?? 'Backup paused. Check your connection.')
        : lastSyncLabel(cloud.lastSync, DateTime.now());
    return _SectionCard(
      title: 'Account',
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            cloud.status == CloudStatus.error
                ? LucideIcons.cloudAlert
                : LucideIcons.cloudCheck,
            color: cloud.status == CloudStatus.error
                ? colors.error
                : fit.accentText,
          ),
          title: Text(
            cloud.account ?? 'Signed in',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '$status\nAutomatic: after every change and each morning',
          ),
          trailing: syncing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : IconButton(
                  tooltip: 'Back up now',
                  icon: const Icon(LucideIcons.refreshCw),
                  onPressed: () async {
                    final ok = await n.syncNow();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      fitSnackBar(
                        content: Text(
                          ok
                              ? 'All backed up'
                              : 'Could not back up. Check your connection.',
                        ),
                      ),
                    );
                  },
                ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.logOut, color: colors.onSurfaceVariant),
          title: const Text('Sign out'),
          subtitle: const Text('Your data stays in your account'),
          onTap: () async {
            final ok = await _confirm(
              context,
              title: 'Sign out?',
              body:
                  'Your data is saved to your account. This phone will be '
                  'emptied so the next person starts fresh; sign in again to '
                  'get everything back.',
              action: 'Sign out',
            );
            if (ok) await n.signOut();
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.userX, color: colors.error),
          title: Text('Delete account', style: TextStyle(color: colors.error)),
          subtitle: const Text('Removes the account and all backed-up data'),
          onTap: () async {
            final ok = await _confirm(
              context,
              title: 'Delete your account?',
              body:
                  'This permanently deletes your account, your backed-up logs '
                  'and photos, and the data on this phone. It cannot be undone.',
              action: 'Delete account',
              danger: true,
            );
            if (!ok) return;
            try {
              await n.deleteAccount();
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                fitSnackBar(
                  content: const Text(
                    'Could not delete the account. Connect to the internet '
                    'and try again.',
                  ),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}
