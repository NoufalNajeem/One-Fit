import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/water_fill.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Phase 5 Water Tracker modal sheet:
/// - Living animated WaterFill bottle
/// - Preset chips (long-press to customize presets)
/// - Large 56dp circular -/+ custom stepper
/// - 5-second undo snackbar + automatic waking-hour reminder sync
class WaterTrackerSheet extends ConsumerStatefulWidget {
  const WaterTrackerSheet({super.key});

  @override
  ConsumerState<WaterTrackerSheet> createState() => _WaterTrackerSheetState();
}

class _WaterTrackerSheetState extends ConsumerState<WaterTrackerSheet> {
  int _customAmountMl = 250;

  Future<void> _logWater(int amountMl) async {
    Haptics.light();
    final waterLog = ref.read(waterLogProvider.notifier);
    final entry = await waterLog.addWater(amountMl);
    final unitSystem = ref.read(userProfileProvider).unitSystem;

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      fitSnackBar(
        persist: false,
        duration: undoSnackBarDuration,
        content: Text(
          'Water logged (${UnitConverter.formatWater(amountMl, unitSystem)})',
        ),
        action: SnackBarAction(
          label: 'Undo',
          // The notifier outlives this sheet, which closes right below.
          onPressed: () => waterLog.removeEntry(entry.id),
        ),
      ),
    );
    // Logged: close the sheet instead of leaving it open.
    Navigator.of(context).pop();
  }

  Future<void> _editPresetChip(int index, int currentMl) async {
    final controller = TextEditingController(text: '$currentMl');
    final nextVal = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Edit preset amount'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: false),
          decoration: const InputDecoration(
            labelText: 'Amount',
            suffixText: 'ml',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed >= 50 && parsed <= 2000) {
                Navigator.pop(dialogCtx, parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (nextVal != null) {
      final profile = ref.read(userProfileProvider);
      final updated = [...profile.waterPresetsMl];
      if (index < updated.length) {
        updated[index] = nextVal;
        await ref
            .read(userProfileProvider.notifier)
            .updateProfile(profile.copyWith(waterPresetsMl: updated));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final consumedMl = ref.watch(todayWaterMlProvider);
    final logs = ref.watch(waterLogProvider);
    final numFmt = NumberFormat.decimalPattern();
    final ratio = (consumedMl / plan.waterGoalMl).clamp(0.0, 1.0);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hydration', style: text.headlineMedium),
              const SizedBox(height: Gap.xs),
              Text(
                '${numFmt.format(consumedMl)} of ${numFmt.format(plan.waterGoalMl)} ml (${(ratio * 100).round()}%)',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.lg),
              Center(
                child: WaterFill(
                  level: ratio,
                  color: fit.water,
                  width: 96,
                  height: 152,
                  semanticsValue:
                      '${numFmt.format(consumedMl)} of ${numFmt.format(plan.waterGoalMl)} ml',
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text(
                'Quick presets (long press to edit)',
                style: text.labelSmall,
              ),
              const SizedBox(height: Gap.xs),
              Wrap(
                spacing: Gap.xs,
                runSpacing: Gap.xs,
                children: [
                  for (var i = 0; i < profile.waterPresetsMl.length; i++)
                    GestureDetector(
                      onLongPress: () =>
                          _editPresetChip(i, profile.waterPresetsMl[i]),
                      child: FilledButton.tonalIcon(
                        onPressed: () => _logWater(profile.waterPresetsMl[i]),
                        icon: Icon(
                          LucideIcons.droplets,
                          size: 18,
                          color: fit.water,
                        ),
                        label: Text(
                          '+${UnitConverter.formatWater(profile.waterPresetsMl[i], profile.unitSystem)}',
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Gap.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: FilledButton.tonal(
                      onPressed: _customAmountMl <= 50
                          ? null
                          : () => setState(() => _customAmountMl -= 50),
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Icon(
                        LucideIcons.minus,
                        semanticLabel: 'Decrease water amount',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.lg),
                  Column(
                    children: [
                      Text('$_customAmountMl', style: text.displaySmall),
                      Text('ml', style: text.labelSmall),
                    ],
                  ),
                  const SizedBox(width: Gap.lg),
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: FilledButton.tonal(
                      onPressed: _customAmountMl >= 1500
                          ? null
                          : () => setState(() => _customAmountMl += 50),
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Icon(
                        LucideIcons.plus,
                        semanticLabel: 'Increase water amount',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _logWater(_customAmountMl),
                  child: const Text('Log water'),
                ),
              ),
              if (logs.isNotEmpty) ...[
                const SizedBox(height: Gap.lg),
                Text("Today's entries", style: text.titleMedium),
                const SizedBox(height: Gap.xs),
                ...logs
                    .take(5)
                    .map(
                      (entry) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          LucideIcons.droplets,
                          color: fit.water,
                          size: 18,
                        ),
                        title: Text(
                          UnitConverter.formatWater(
                            entry.amountMl,
                            profile.unitSystem,
                          ),
                        ),
                        subtitle: Text(
                          DateFormat.jm().format(entry.loggedAt),
                          style: text.labelSmall,
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove water entry',
                          onPressed: () => ref
                              .read(waterLogProvider.notifier)
                              .removeEntry(entry.id),
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
