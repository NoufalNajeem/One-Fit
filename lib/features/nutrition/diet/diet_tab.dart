import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/diet_models.dart';
import '../../../core/models/fitness_models.dart';
import '../../../core/providers/diet_providers.dart';
import '../../../core/providers/fit_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/diet_planner.dart';
import '../../../core/utils/food_quantity.dart';
import 'diet_food_check_sheet.dart';
import 'diet_food_picker_sheet.dart';
import 'diet_texts.dart';
import 'diet_wizard_screen.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/undo_snack_bar.dart';

/// The "Your diet" tab: starts the question flow, then shows the day's plan.
class DietTab extends ConsumerWidget {
  const DietTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(dietPlanProvider);
    final catalog = ref.watch(dietCatalogProvider);

    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load the food list.'),
            const SizedBox(height: Gap.sm),
            FilledButton.tonal(
              onPressed: () => ref.invalidate(dietCatalogProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
      data: (foods) => plan == null
          ? const _DietIntro()
          : _DietPlanView(plan: plan, catalog: foods),
    );
  }
}

Future<void> openDietWizard(BuildContext context, {DietPreferences? initial}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => DietWizardScreen(initial: initial)),
  );
}

// ---------------------------------------------------------------- intro

class _DietIntro extends StatelessWidget {
  const _DietIntro();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    const points = [
      (
        'Built from your profile',
        'Your age, weight, activity and goal set the calories and protein.',
      ),
      (
        'A safe, steady pace',
        'We suggest losing or gaining 0.25 to 0.5 kg a week.',
      ),
      (
        'Your food, your meals',
        'Choose your eating style, what to avoid, and the foods you like.',
      ),
      (
        'Balanced every day',
        'Carbs, protein, fat and fibre are checked, with fixes when one is low.',
      ),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.md,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.utensils, color: fit.accentText),
                    const SizedBox(width: Gap.xs),
                    Text('Your diet', style: text.headlineMedium),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Get a full day of meals that fits your goal. It takes about a minute.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.md),
                for (final (title, body) in points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: Gap.xs),
                          child: Icon(
                            LucideIcons.check,
                            size: 16,
                            color: fit.steps,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: text.titleMedium),
                              Text(body, style: text.bodyMedium),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: Gap.xs),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    onPressed: () => openDietWizard(context),
                    child: const Text('Create my diet'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        const _Disclaimer(),
      ],
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Card(
      color: colors.surfaceContainerHigh,
      child: Padding(
        padding: Insets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              LucideIcons.heartPulse,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(DietTexts.disclaimerTitle, style: text.titleMedium),
                  const SizedBox(height: Gap.xxs),
                  Text(DietTexts.disclaimer, style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- plan

class _DietPlanView extends ConsumerWidget {
  const _DietPlanView({required this.plan, required this.catalog});

  final DietPlan plan;
  final List<DietFood> catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final byId = ref.watch(dietFoodsByIdProvider);
    final targets = ref.watch(dietTargetsProvider);
    final profile = ref.watch(userProfileProvider);
    final totals = DietPlanner.planTotals(plan, byId);
    final nf = NumberFormat.decimalPattern();
    final gate = DietPlanner.gate(
      plan.preferences.healthFlags,
      age: profile.age,
    );

    // Out of step with today's targets (a new weigh-in or goal change)?
    final drift = targets.kcal <= 0
        ? 0.0
        : (totals.kcal - targets.kcal).abs() / targets.kcal;

    // Largest shortfall first.
    final gaps =
        <DietNutrient>[
          for (final n in DietNutrient.values)
            if (totals.of(n) <
                targets.of(n) * (n == DietNutrient.carbs ? 0.85 : 0.9))
              n,
        ]..sort(
          (a, b) => (totals.of(a) / targets.of(a)).compareTo(
            totals.of(b) / targets.of(b),
          ),
        );
    final over = totals.kcal > targets.kcal * 1.08;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.md,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        // Summary and bars
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Your diet', style: text.headlineMedium),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      onSelected: (v) async {
                        switch (v) {
                          case 'edit':
                            await openDietWizard(
                              context,
                              initial: plan.preferences,
                            );
                          case 'rebuild':
                            await ref.read(dietPlanProvider.notifier).rebuild();
                          case 'logall':
                            final n = await ref
                                .read(dietPlanProvider.notifier)
                                .logAll();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  fitSnackBar(
                                    content: Text(
                                      '$n foods added to today\'s log',
                                    ),
                                  ),
                                );
                            }
                          case 'delete':
                            await ref.read(dietPlanProvider.notifier).clear();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text('Change my choices'),
                        ),
                        PopupMenuItem(
                          value: 'rebuild',
                          child: Text('Show different foods'),
                        ),
                        PopupMenuItem(
                          value: 'logall',
                          child: Text('Log all meals today'),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete this diet'),
                        ),
                      ],
                    ),
                  ],
                ),
                Text(switch (profile.goalType) {
                  GoalType.maintain => 'Maintain your weight',
                  GoalType.lose =>
                    'Lose ${DietPlanner.paceLabel(profile.goalPace)}',
                  GoalType.fatLoss =>
                    'Lose fat, ${DietPlanner.paceLabel(profile.goalPace)}',
                  GoalType.gain =>
                    'Gain muscle, ${DietPlanner.paceLabel(profile.goalPace)}',
                  GoalType.weightGain =>
                    'Gain weight, ${DietPlanner.paceLabel(profile.goalPace, goal: GoalType.weightGain)}',
                }, style: text.titleMedium?.copyWith(color: fit.accentText)),
                const SizedBox(height: Gap.sm),
                _Bar(
                  label: 'Calories',
                  value: totals.kcal,
                  target: targets.kcal,
                  unit: 'kcal',
                  color: fit.calories,
                  fmt: nf,
                ),
                _Bar(
                  label: 'Protein',
                  value: totals.protein,
                  target: targets.protein,
                  unit: 'g',
                  color: fit.protein,
                  fmt: nf,
                ),
                _Bar(
                  label: 'Carbs',
                  value: totals.carbs,
                  target: targets.carbs,
                  unit: 'g',
                  color: fit.carbs,
                  fmt: nf,
                ),
                _Bar(
                  label: 'Fat',
                  value: totals.fat,
                  target: targets.fat,
                  unit: 'g',
                  color: fit.fat,
                  fmt: nf,
                ),
                _Bar(
                  label: 'Fibre',
                  value: totals.fiber,
                  target: targets.fiber,
                  unit: 'g',
                  color: fit.steps,
                  fmt: nf,
                  atLeast: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.sm),
        DietFoodCheckCard(plan: plan),
        if (drift > 0.08) ...[
          const SizedBox(height: Gap.sm),
          _Banner(
            icon: LucideIcons.refreshCw,
            text: 'Your targets have changed since this plan was made, for example after a new weigh-in.',
            action: 'Rebalance portions',
            onAction: () => ref.read(dietPlanProvider.notifier).rebalance(),
          ),
        ],
        if (over && drift <= 0.08) ...[
          const SizedBox(height: Gap.sm),
          _Banner(
            icon: LucideIcons.lightbulb,
            text:
                'This plan is ${(totals.kcal - targets.kcal).round()} kcal above your target. Lower a portion or two.',
          ),
        ],
        // Fixes for what is short
        for (final n in gaps.take(2)) ...[
          const SizedBox(height: Gap.sm),
          _GapCard(
            nutrient: n,
            shortBy: targets.of(n) - totals.of(n),
            plan: plan,
            catalog: catalog,
          ),
        ],
        const SizedBox(height: Gap.sm),
        _BalanceCard(
          items: DietPlanner.balance(plan: plan, byId: byId, targets: targets),
        ),
        if (gate.level != GateLevel.ok) ...[
          const SizedBox(height: Gap.sm),
          _Banner(
            icon: LucideIcons.heartPulse,
            text: '${gate.title}. ${gate.notes.join(' ')}',
          ),
        ],
        const SizedBox(height: Gap.md),
        for (final meal in plan.meals) ...[
          _MealCard(meal: meal, plan: plan, catalog: catalog, byId: byId),
          const SizedBox(height: Gap.sm),
        ],
        const SizedBox(height: Gap.xs),
        const _Disclaimer(),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    required this.color,
    required this.fmt,
    this.atLeast = false,
  });

  final String label;
  final double value;
  final double target;
  final String unit;
  final Color color;
  final NumberFormat fmt;

  /// Fibre is a minimum: going above is fine.
  final bool atLeast;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final ratio = target <= 0 ? 0.0 : value / target;
    final over = !atLeast && ratio > 1.1;
    final short = ratio < (atLeast ? 0.9 : 0.9);
    final status = over
        ? '${fmt.format((value - target).round())} over'
        : short
        ? '${fmt.format((target - value).round())} short'
        : 'on target';
    final barColor = over ? fit.warning : color;

    return Semantics(
      label:
          '$label ${fmt.format(value.round())} of ${fmt.format(target.round())} $unit, $status',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: Gap.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(label, style: text.labelLarge)),
                  Text(
                    '${fmt.format(value.round())} / ${fmt.format(target.round())} $unit',
                    style: text.labelLarge,
                  ),
                  const SizedBox(width: Gap.xs),
                  SizedBox(
                    width: 72,
                    child: Text(
                      status,
                      textAlign: TextAlign.end,
                      style: text.labelSmall?.copyWith(
                        color: (over || short) ? fit.warning : fit.steps,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxs),
              ClipRRect(
                borderRadius: BorderRadius.circular(Gap.xxs),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: fit.ringTrack,
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    return Card(
      color: fit.warning.withValues(alpha: 0.12),
      child: Padding(
        padding: Insets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: fit.warning),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: context.text.bodyMedium),
                  if (action != null) ...[
                    const SizedBox(height: Gap.xs),
                    FilledButton.tonal(
                      onPressed: onAction,
                      child: Text(action!),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GapCard extends ConsumerWidget {
  const _GapCard({
    required this.nutrient,
    required this.shortBy,
    required this.plan,
    required this.catalog,
  });

  final DietNutrient nutrient;
  final double shortBy;
  final DietPlan plan;
  final List<DietFood> catalog;

  double _per(DietFood f) => switch (nutrient) {
    DietNutrient.protein => f.food.proteinG,
    DietNutrient.carbs => f.food.carbsG,
    DietNutrient.fat => f.food.fatG,
    DietNutrient.fiber => f.food.fiberG,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final picks = DietPlanner.suggest(
      nutrient: nutrient,
      catalog: catalog,
      prefs: plan.preferences,
    );
    if (picks.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${nutrient.label} is ${shortBy.round()} g short',
              style: text.titleMedium?.copyWith(color: fit.accentText),
            ),
            const SizedBox(height: Gap.xxs),
            Text('Tap a food to add it to a meal.', style: text.labelSmall),
            const SizedBox(height: Gap.xs),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final f in picks)
                  ActionChip(
                    avatar: Icon(
                      LucideIcons.plus,
                      size: 14,
                      color: fit.accentText,
                    ),
                    label: Text(
                      '${f.food.name.split(RegExp(r'\s*[\(,]')).first} (+${_per(f).round()} g)',
                    ),
                    onPressed: () async {
                      Haptics.light();
                      final slot = await _chooseMeal(context, plan);
                      if (slot == null) return;
                      // Enough servings to cover the gap, in half steps.
                      final s =
                          ((shortBy / _per(f).clamp(1, 1000)) * 2).round() / 2;
                      await ref
                          .read(dietPlanProvider.notifier)
                          .add(
                            slot,
                            f.id,
                            s.clamp(0.5, f.entry.max).toDouble(),
                          );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks which meal a food should go into.
Future<DietSlot?> _chooseMeal(BuildContext context, DietPlan plan) {
  return showModalBottomSheet<DietSlot>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add to which meal?', style: ctx.text.titleLarge),
            const SizedBox(height: Gap.xs),
            for (final m in plan.meals)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.slot.label),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => Navigator.pop(ctx, m.slot),
              ),
          ],
        ),
      ),
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.items});

  final List<BalanceItem> items;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final missing = items.where((i) => !i.ok).toList();
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Is it balanced?', style: text.titleMedium),
            const SizedBox(height: Gap.xs),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final i in items)
                  Chip(
                    avatar: Icon(
                      i.ok ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: 16,
                      color: i.ok ? fit.steps : fit.warning,
                    ),
                    label: Text(i.label),
                    side: BorderSide(
                      color: i.ok ? colors.outlineVariant : fit.warning,
                    ),
                  ),
              ],
            ),
            for (final m in missing) ...[
              const SizedBox(height: Gap.xs),
              Text('${m.label}: ${m.hint}', style: text.labelSmall),
            ],
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- meals

class _MealCard extends ConsumerWidget {
  const _MealCard({
    required this.meal,
    required this.plan,
    required this.catalog,
    required this.byId,
  });

  final PlannedMeal meal;
  final DietPlan plan;
  final List<DietFood> catalog;
  final Map<String, DietFood> byId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final notifier = ref.read(dietPlanProvider.notifier);
    final t = DietPlanner.mealTotals(meal, byId);

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meal.slot.label, style: text.titleLarge),
                      Text(meal.slot.timeHint, style: text.labelSmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${t.kcal.round()} kcal', style: text.titleMedium),
                    Text(
                      'P ${t.protein.round()}  C ${t.carbs.round()}  F ${t.fat.round()}',
                      style: text.labelSmall,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            if (meal.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                child: Text(
                  'Nothing here yet. Add a food.',
                  style: text.bodyMedium,
                ),
              ),
            for (final item in meal.items)
              if (byId[item.foodId] case final DietFood f)
                _ItemRow(
                  food: f,
                  item: item,
                  onChanged: (s) => notifier.setServings(meal.slot, f.id, s),
                  onRemove: () => notifier.remove(meal.slot, f.id),
                  onSwap: () async {
                    final pick = await showDietFoodPicker(
                      context,
                      catalog: catalog,
                      prefs: plan.preferences,
                      slot: meal.slot,
                      startRole: f.role,
                    );
                    if (pick != null) {
                      await notifier.swap(meal.slot, f.id, pick);
                    }
                  },
                ),
            const SizedBox(height: Gap.xs),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final pick = await showDietFoodPicker(
                      context,
                      catalog: catalog,
                      prefs: plan.preferences,
                      slot: meal.slot,
                    );
                    if (pick != null) await notifier.add(meal.slot, pick.id, 1);
                  },
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add food'),
                ),
                IconButton(
                  tooltip:
                      'Show different foods for ${meal.slot.label.toLowerCase()}',
                  onPressed: () => notifier.shuffle(meal.slot),
                  icon: const Icon(LucideIcons.refreshCw, size: 18),
                ),
                const Spacer(),
                FilledButton.tonal(
                  onPressed: meal.items.isEmpty
                      ? null
                      : () async {
                          Haptics.light();
                          final n = await notifier.logMeal(meal.slot);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(
                              fitSnackBar(
                                content: Text(
                                  '${meal.slot.label} logged ($n foods)',
                                ),
                              ),
                            );
                        },
                  style: FilledButton.styleFrom(
                    foregroundColor: fit.accentText,
                  ),
                  child: const Text('Log meal'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.food,
    required this.item,
    required this.onChanged,
    required this.onRemove,
    required this.onSwap,
  });

  final DietFood food;
  final PlannedFood item;
  final ValueChanged<double> onChanged;
  final VoidCallback onRemove;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fd = food.food;
    final step = DietTexts.step(fd);
    final kcal = (fd.calories * item.servings).round();
    final name = fd.name.split(RegExp(r'\s*\(')).first;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: text.titleMedium),
                Text(
                  '${DietTexts.portion(fd, item.servings)}, $kcal kcal',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Less $name',
            onPressed: item.servings - step < 0.25
                ? null
                : () => onChanged(
                    double.parse(FoodQuantity.trim(item.servings - step)),
                  ),
            icon: const Icon(LucideIcons.minus, size: 18),
          ),
          IconButton(
            tooltip: 'More $name',
            onPressed: item.servings + step > food.entry.max * 2
                ? null
                : () => onChanged(
                    double.parse(FoodQuantity.trim(item.servings + step)),
                  ),
            icon: const Icon(LucideIcons.plus, size: 18),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options for $name',
            onSelected: (v) => v == 'swap' ? onSwap() : onRemove(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'swap',
                child: Text('Swap for another food'),
              ),
              PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ],
      ),
    );
  }
}
