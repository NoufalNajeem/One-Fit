import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/ble_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/ble_sensor_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import 'water_sheet.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Quick-add action sheet opened from the Today / Nutrition FloatingActionButton.
class QuickAddSheet extends ConsumerWidget {
  const QuickAddSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final text = context.text;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Quick add', style: text.headlineMedium),
            const SizedBox(height: Gap.xs),
            Text('Log an entry in two taps.', style: text.bodyMedium),
            const SizedBox(height: Gap.md),
            _QuickTile(
              icon: LucideIcons.utensils,
              color: fit.calories,
              title: 'Log food',
              subtitle: 'Search foods or add a custom meal',
              onTap: () {
                Navigator.pop(context);
                ref.read(foodSearchRequestProvider.notifier).request();
                ref.read(navTabProvider.notifier).select(1);
              },
            ),
            const SizedBox(height: Gap.xs),
            _QuickTile(
              icon: LucideIcons.droplets,
              color: fit.water,
              title: 'Log water',
              subtitle: 'Quick presets or custom volume',
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => const WaterTrackerSheet(),
                );
              },
            ),
            const SizedBox(height: Gap.xs),
            _QuickTile(
              icon: LucideIcons.scale,
              color: fit.accentText,
              title: 'Log weight',
              subtitle: 'Record today\'s weigh-in',
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => const WeightLogSheet(),
                );
              },
            ),
            const SizedBox(height: Gap.xs),
            _QuickTile(
              icon: LucideIcons.dumbbell,
              color: fit.steps,
              title: 'Start workout',
              subtitle: 'Today\'s plan or a custom workout',
              onTap: () {
                // The Workouts tab opens its Start choices straight away.
                Navigator.pop(context);
                ref.read(startWorkoutRequestProvider.notifier).request();
                ref.read(navTabProvider.notifier).select(2);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.xxs,
        ),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(title, style: text.titleMedium),
        subtitle: Text(subtitle, style: text.bodyMedium),
        trailing: const Icon(LucideIcons.chevronRight, size: 18),
        onTap: onTap,
      ),
    );
  }
}

/// Fast weight check-in modal with date selection and metric/imperial formatting.
class WeightLogSheet extends ConsumerStatefulWidget {
  const WeightLogSheet({super.key});

  @override
  ConsumerState<WeightLogSheet> createState() => _WeightLogSheetState();
}

class _WeightLogSheetState extends ConsumerState<WeightLogSheet> {
  late double _weightKg;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final entries = ref.read(weightEntriesProvider);
    final profile = ref.read(userProfileProvider);
    _weightKg = entries.isNotEmpty ? entries.last.weightKg : profile.weightKg;
    _selectedDate = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final profile = ref.watch(userProfileProvider);
    final dateFmt = DateFormat.MMMEd();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Log weight', style: text.headlineMedium),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime.now().subtract(
                        const Duration(days: 365),
                      ),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) setState(() => _selectedDate = picked);
                  },
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(dateFmt.format(_selectedDate)),
                ),
              ],
            ),
            const _ScaleReadingCard(),
            const SizedBox(height: Gap.lg),
            Center(
              child: Text(
                UnitConverter.formatWeight(_weightKg, profile.unitSystem),
                style: text.displaySmall,
              ),
            ),
            const SizedBox(height: Gap.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: FilledButton.tonal(
                    onPressed: _weightKg <= 30.5
                        ? null
                        : () => setState(() => _weightKg -= 0.2),
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(
                      LucideIcons.minus,
                      semanticLabel: 'Decrease weight',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Slider(
                    value: _weightKg,
                    min: 30,
                    max: 220,
                    divisions: 380,
                    onChanged: (v) => setState(() => _weightKg = v),
                  ),
                ),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 56,
                  height: 56,
                  child: FilledButton.tonal(
                    onPressed: _weightKg >= 219.5
                        ? null
                        : () => setState(() => _weightKg += 0.2),
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(
                      LucideIcons.plus,
                      semanticLabel: 'Increase weight',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  Haptics.light();
                  final key = DateFormat('yyyy-MM-dd').format(_selectedDate);
                  await ref
                      .read(weightEntriesProvider.notifier)
                      .logWeight(weightKg: _weightKg, dateKey: key);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(fitSnackBar(content: Text('Weight logged')));
                },
                child: const Text('Log weight'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A live reading from a paired Bluetooth scale, saved with one tap. With a
/// scale paired before but not connected, offers a one-tap reconnect.
class _ScaleReadingCard extends ConsumerWidget {
  const _ScaleReadingCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final ble = ref.watch(bleDevicesProvider);
    final scale = ble.scale;
    final reading = ble.weight;
    final units = ref.watch(userProfileProvider).unitSystem;
    final notifier = ref.read(bleDevicesProvider.notifier);
    if (!ref.watch(bluetoothEnabledProvider)) return const SizedBox.shrink();

    if (reading != null) {
      final value = UnitConverter.formatWeight(reading.weightKg, units);
      return Padding(
        padding: const EdgeInsets.only(top: Gap.md),
        child: Card(
          child: Padding(
            padding: Insets.card,
            child: Row(
              children: [
                Icon(LucideIcons.scale, color: fit.accentText),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: text.titleLarge),
                      Text(
                        'From ${scale.deviceName ?? scale.savedName ?? 'your scale'}',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    Haptics.light();
                    await ref
                        .read(weightEntriesProvider.notifier)
                        .logWeight(
                          weightKg: reading.weightKg,
                          dateKey: DateFormat('yyyy-MM-dd')
                              .format(DateTime.now()),
                        );
                    notifier.clearWeight();
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      fitSnackBar(
                        content: Text('Saved $value from your scale'),
                      ),
                    );
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (scale.isConnected) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.sm),
        child: Row(
          children: [
            Icon(LucideIcons.bluetoothConnected, size: 16, color: fit.steps),
            const SizedBox(width: Gap.xs),
            Expanded(
              child: Text(
                'Scale connected. Step on it to read your weight.',
                style: text.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }
    if (scale.savedId != null) {
      final busy = scale.status == BleLinkStatus.connecting;
      return Padding(
        padding: const EdgeInsets.only(top: Gap.xs),
        child: TextButton.icon(
          onPressed: busy
              ? null
              : () => notifier.reconnect(BleDeviceKind.scale),
          icon: const Icon(LucideIcons.bluetooth, size: 16),
          label: Text(
            busy ? 'Connecting…' : 'Connect ${scale.savedName ?? 'scale'}',
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
