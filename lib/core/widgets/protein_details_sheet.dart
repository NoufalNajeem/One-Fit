import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/fitness_models.dart';
import '../providers/fit_providers.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/health_calculators.dart';
import '../utils/haptics.dart';

/// Shows the dynamic protein target breakdown ("Why this number") and up to 3
/// quick-log suggestions from Kerala / preferred protein foods to close any gap.
Future<void> showProteinDetailsSheet(
  BuildContext context, {
  required WidgetRef ref,
  required NutritionPlan plan,
  required DailyNutritionTotals totals,
  required UserProfile profile,
  required List<FoodItem> allFoods,
}) async {
  final pPlan = plan.proteinPlan;
  final remainingG = math.max(0.0, pPlan.targetGrams - totals.proteinG);
  final suggestions = HealthCalculators.suggestProteinGapFoods(
    remainingProteinG: remainingG,
    foods: allFoods,
    cuisine: profile.cuisinePreference,
  );

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      final text = sheetCtx.text;
      final fit = sheetCtx.fit;
      final colors = sheetCtx.colors;

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.beef, color: fit.protein, size: 22),
                  const SizedBox(width: Gap.xs),
                  Expanded(
                    child: Text(
                      'Protein goal: ${pPlan.targetGrams.round()} g / day',
                      style: text.headlineMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxs),
              Text(
                'Target range: ${pPlan.minGrams.round()}–${pPlan.maxGrams.round()} g / day',
                style: text.titleMedium?.copyWith(color: fit.accentText),
              ),
              const SizedBox(height: Gap.md),
              Card(
                color: colors.surfaceContainerHigh,
                child: Padding(
                  padding: Insets.card,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Why this number', style: text.titleMedium),
                      const SizedBox(height: Gap.xs),
                      Text(
                        '${pPlan.referenceWeightKg.toStringAsFixed(1)} kg × ${pPlan.factorUsed.toStringAsFixed(1)} g/kg = '
                        '${(pPlan.referenceWeightKg * pPlan.factorUsed).round()} g'
                        '${pPlan.usedBmiReferenceCap ? ' (capped at BMI 25 reference weight)' : ''}.',
                        style: text.bodyLarge,
                      ),
                      const SizedBox(height: Gap.xxs),
                      Text(pPlan.reason, style: text.bodyMedium),
                      if (pPlan.kcalCapped) ...[
                        const SizedBox(height: Gap.xxs),
                        Text(
                          'Clamped to 45% of daily calorie budget to keep carbs and fats balanced.',
                          style: text.bodyMedium?.copyWith(
                            color: fit.accentText,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Gap.md),
              if (remainingG > 1 && suggestions.isNotEmpty) ...[
                Text(
                  '${remainingG.round()} g protein to go today',
                  style: text.titleMedium,
                ),
                const SizedBox(height: Gap.xxs),
                Text(
                  'Quick additions that help close the gap:',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.sm),
                ...suggestions.map(
                  (item) => Card(
                    child: ListTile(
                      dense: true,
                      title: Text(item.name, style: text.bodyLarge),
                      subtitle: Text(
                        '${item.servingLabel} • +${item.proteinG.round()} g protein • ${item.calories.round()} kcal',
                        style: text.bodyMedium,
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () async {
                          Haptics.light();
                          await ref
                              .read(foodLogProvider.notifier)
                              .logFood(
                                food: item,
                                mealSlot: MealSlot.forHour(DateTime.now().hour),
                              );
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                        child: const Text('Add'),
                      ),
                    ),
                  ),
                ),
              ] else if (remainingG <= 1) ...[
                Row(
                  children: [
                    Icon(LucideIcons.circleCheck, color: fit.steps, size: 18),
                    const SizedBox(width: Gap.xs),
                    Text(
                      'Daily protein target reached (${totals.proteinG.round()} g).',
                      style: text.bodyLarge?.copyWith(color: fit.steps),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
