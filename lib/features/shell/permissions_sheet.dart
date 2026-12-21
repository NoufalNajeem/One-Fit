import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/providers/activity_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sensor_health_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

bool get _isPhone => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Shown once after install (or after this update) so reminders arrive on
/// time: asks for every permission Fit One needs, with a reason for each.
Future<void> maybeShowPermissionsOnce(BuildContext context) async {
  if (!_isPhone || FitStorage.loadPermissionsPrompted()) return;
  await FitStorage.savePermissionsPrompted();
  if (!context.mounted) return;
  await showPermissionsSheet(context);
}

Future<void> showPermissionsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const PermissionsSheet(),
  );
}

class _Item {
  const _Item(this.icon, this.title, this.why, this.check, this.ask);
  final IconData icon;
  final String title;
  final String why;
  final Future<bool> Function() check;
  final Future<void> Function() ask;
}

class PermissionsSheet extends ConsumerStatefulWidget {
  const PermissionsSheet({super.key});

  @override
  ConsumerState<PermissionsSheet> createState() => _PermissionsSheetState();
}

class _PermissionsSheetState extends ConsumerState<PermissionsSheet>
    with WidgetsBindingObserver {
  final Map<String, bool> _ok = {};

  late final List<_Item> _items = [
    _Item(
      LucideIcons.bell,
      'Notifications',
      'Water, move and summary reminders, with your phone\'s usual sound.',
      NotificationService.instance.notificationsAllowed,
      () async => NotificationService.instance.requestPermissions(),
    ),
    if (_isPhone && Platform.isAndroid)
      _Item(
        LucideIcons.alarmClock,
        'On-time reminders',
        'Lets reminders arrive at the set minute instead of late.',
        NotificationService.instance.exactTimeAllowed,
        NotificationService.instance.requestExactTime,
      ),
    if (_isPhone && Platform.isAndroid)
      _Item(
        LucideIcons.batteryCharging,
        'No battery limits',
        'Stops the phone from silencing Fit One reminders to save battery.',
        () async {
          try {
            return await Permission.ignoreBatteryOptimizations.isGranted;
          } catch (_) {
            return false;
          }
        },
        () async {
          try {
            await Permission.ignoreBatteryOptimizations.request();
          } catch (_) {}
        },
      ),
    _Item(
      LucideIcons.footprints,
      'Physical activity',
      'Counts your steps with the phone\'s step sensor.',
      () async {
        try {
          return Platform.isAndroid
              ? await Permission.activityRecognition.isGranted
              : await Permission.sensors.isGranted;
        } catch (_) {
          return false;
        }
      },
      () async {
        await SensorHealthService.instance.requestActivityPermission();
      },
    ),
    _Item(
      LucideIcons.watch,
      Platform.isIOS ? 'Apple Health' : 'Health Connect',
      'Reads steps, sleep and heart rate from your watch app. Optional.',
      SensorHealthService.instance.hasHealthPermission,
      () async {
        await ref.read(activityProvider.notifier).syncWithHealth();
      },
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Some permissions are granted on a system page; recheck on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    for (final i in _items) {
      final v = await i.check();
      if (!mounted) return;
      setState(() => _ok[i.title] = v);
    }
  }

  Future<void> _allowAll() async {
    for (final i in _items) {
      if (_ok[i.title] == true) continue;
      await i.ask();
      if (!mounted) return;
      setState(() {});
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Let reminders reach you', style: text.headlineMedium),
            const SizedBox(height: Gap.xxs),
            Text(
              'Fit One works without these, but reminders can arrive late or '
              'not at all. You can change them any time in Settings.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.sm),
            for (final i in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(i.icon, color: fit.accentText),
                title: Text(i.title),
                subtitle: Text(i.why),
                trailing: _ok[i.title] == true
                    ? Icon(LucideIcons.circleCheck, color: fit.success)
                    : TextButton(
                        onPressed: () async {
                          await i.ask();
                          await _refresh();
                        },
                        child: const Text('Allow'),
                      ),
              ),
            const SizedBox(height: Gap.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _items.every((i) => _ok[i.title] == true)
                    ? () => Navigator.pop(context)
                    : _allowAll,
                child: Text(
                  _items.every((i) => _ok[i.title] == true)
                      ? 'All set'
                      : 'Allow all',
                ),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Not now',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
