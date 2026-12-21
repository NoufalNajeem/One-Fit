import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/catalog_providers.dart';
import '../providers/fit_providers.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/health_calculators.dart';
import 'protein_details_sheet.dart';

/// "89 g protein to go" with a few Kerala-friendly foods that close the gap,
/// and a "Why 130g?" button that explains the target.
class ProteinToGoCard extends ConsumerWidget {
  const ProteinToGoCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final text = context.text;
    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final totals = ref.watch(todayNutritionTotalsProvider);
    final allFoods = ref.watch(allFoodsProvider).value ?? const [];

    final remaining = math.max(
      0.0,
      plan.proteinPlan.targetGrams - totals.proteinG,
    );
    final suggestions = HealthCalculators.suggestProteinGapFoods(
      remainingProteinG: remaining,
      foods: allFoods,
      cuisine: profile.cuisinePreference,
    );

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.beef, color: fit.protein, size: 18),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text(
                    remaining > 1
                        ? '${remaining.round()} g protein to go'
                        : 'Protein goal reached (${totals.proteinG.round()} g)',
                    style: text.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => showProteinDetailsSheet(
                    context,
                    ref: ref,
                    plan: plan,
                    totals: totals,
                    profile: profile,
                    allFoods: allFoods,
                  ),
                  child: Text('Why ${plan.proteinPlan.targetGrams.round()}g?'),
                ),
              ],
            ),
            if (remaining > 2 && suggestions.isNotEmpty) ...[
              const SizedBox(height: Gap.xxs),
              Text(
                'Try: ${suggestions.map((f) => '${f.name.split('(').first.trim()} (${f.proteinG.round()}g)').join(' · ')}',
                style: text.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
