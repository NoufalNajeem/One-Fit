import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/diet_models.dart';
import '../../../core/models/fitness_models.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/providers/diet_providers.dart';
import '../../../core/providers/fit_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/diet_compatibility.dart';
import '../../../core/utils/food_search.dart';
import '../../../core/widgets/undo_snack_bar.dart';

/// "Does it fit my diet?": search any food and see if it suits this diet.
class DietFoodCheckCard extends StatelessWidget {
  const DietFoodCheckCard({super.key, required this.plan});

  final DietPlan plan;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Semantics(
      button: true,
      label: 'Check a food: does it fit my diet?',
      child: ExcludeSemantics(
        child: Material(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.input),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.input),
            onTap: () => showDietFoodCheckSheet(context, plan),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.md,
                vertical: Gap.sm,
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.search, color: colors.onSurfaceVariant),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Does it fit my diet?', style: text.titleSmall),
                        Text(
                          'Search any food (Manglish works) to check it',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showDietFoodCheckSheet(BuildContext context, DietPlan plan) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: DietFoodCheckSheet(plan: plan),
    ),
  );
}

class DietFoodCheckSheet extends ConsumerStatefulWidget {
  const DietFoodCheckSheet({super.key, required this.plan});

  final DietPlan plan;

  @override
  ConsumerState<DietFoodCheckSheet> createState() => _DietFoodCheckSheetState();
}

class _DietFoodCheckSheetState extends ConsumerState<DietFoodCheckSheet> {
  String _query = '';
  FoodItem? _picked;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final foods = ref.watch(allFoodsProvider).value ?? const <FoodItem>[];
    final byId = ref.watch(dietFoodsByIdProvider);
    final targets = ref.watch(dietTargetsProvider);
    final pref = ref.watch(
      userProfileProvider.select((p) => p.cuisinePreference),
    );
    final prefs = widget.plan.preferences;

    DietCheck checkOf(FoodItem f) => DietCompatibility.check(
      food: f,
      prefs: prefs,
      targets: targets,
      entry: byId[f.id]?.entry,
    );

    final matches = _query.trim().isEmpty
        ? const <FoodMatchResult>[]
        : searchFoods(
            foods: foods,
            query: _query,
            cuisinePreference: pref,
          ).take(40).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Does it fit my diet?', style: text.headlineMedium),
                const SizedBox(height: Gap.xxs),
                Text(
                  'Checked against: ${prefs.pattern.label}'
                  '${prefs.avoid.isEmpty ? '' : ', no ${prefs.avoid.map((a) => a.label.toLowerCase()).join(', ')}'}'
                  ', ${targets.kcal.round()} kcal a day.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.sm),
                TextField(
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'e.g. beef fry, avil milk, puttu',
                    prefixIcon: Icon(LucideIcons.search),
                  ),
                  onChanged: (v) => setState(() {
                    _query = v;
                    _picked = null;
                  }),
                ),
              ],
            ),
          ),
          Expanded(
            child: _picked != null
                ? _CheckDetail(
                    food: _picked!,
                    check: checkOf(_picked!),
                    inDietList: byId.containsKey(_picked!.id),
                    onBack: () => setState(() => _picked = null),
                  )
                : matches.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.xl),
                      child: Text(
                        _query.trim().isEmpty
                            ? 'Type a food to see if it suits your diet.'
                            : 'No food found. Try another spelling.',
                        style: text.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.lg,
                      Gap.xs,
                      Gap.lg,
                      Gap.xl,
                    ),
                    itemCount: matches.length,
                    itemBuilder: (_, i) {
                      final f = matches[i].food;
                      final c = checkOf(f);
                      return Card(
                        margin: const EdgeInsets.only(bottom: Gap.xs),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: Gap.md,
                            vertical: Gap.xxs,
                          ),
                          title: Text(f.name, style: text.titleMedium),
                          subtitle: Text(
                            '${f.servingLabel} · ${f.calories.round()} kcal · P ${f.proteinG.round()} g',
                            style: text.bodySmall,
                          ),
                          trailing: FitBadge(fit: c.fit, compact: true),
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() => _picked = f);
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// A coloured verdict chip.
class FitBadge extends StatelessWidget {
  const FitBadge({super.key, required this.fit, this.compact = false});

  final DietFit fit;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fit;
    final colors = context.colors;
    final (icon, color, short) = switch (fit) {
      DietFit.fits => (LucideIcons.circleCheck, tokens.success, 'Fits'),
      DietFit.sometimes => (
        LucideIcons.circleAlert,
        tokens.warning,
        'Sometimes',
      ),
      DietFit.notForYou => (LucideIcons.circleX, colors.error, 'No'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Gap.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: Gap.xxs),
          Text(
            compact ? short : fit.label,
            style: context.text.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _CheckDetail extends ConsumerWidget {
  const _CheckDetail({
    required this.food,
    required this.check,
    required this.inDietList,
    required this.onBack,
  });

  final FoodItem food;
  final DietCheck check;
  final bool inDietList;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xl),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('Back to results'),
          ),
        ),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(food.name, style: text.titleLarge),
                Text(
                  '${food.servingLabel} · ${food.calories.round()} kcal · '
                  'P ${food.proteinG.round()} · C ${food.carbsG.round()} · '
                  'F ${food.fatG.round()} g',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.sm),
                FitBadge(fit: check.fit),
                if (check.reasons.isNotEmpty) ...[
                  const SizedBox(height: Gap.sm),
                  for (final r in check.reasons)
                    _Line(
                      icon: LucideIcons.info,
                      color: check.fit == DietFit.notForYou
                          ? colors.error
                          : fit.warning,
                      text: r,
                    ),
                ],
                if (check.goodPoints.isNotEmpty) ...[
                  const SizedBox(height: Gap.xs),
                  for (final g in check.goodPoints)
                    _Line(
                      icon: LucideIcons.thumbsUp,
                      color: fit.success,
                      text: g,
                    ),
                ],
                if (check.fit == DietFit.fits && check.reasons.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.xs),
                    child: Text(
                      'Matches your food choices and targets.',
                      style: text.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (check.slots.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text('Add to a meal in your diet', style: text.titleMedium),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (final slot in check.slots)
                if (ref
                    .watch(dietPlanProvider)!
                    .meals
                    .any((m) => m.slot == slot))
                  ActionChip(
                    avatar: const Icon(LucideIcons.plus, size: 16),
                    label: Text(slot.label),
                    onPressed: () async {
                      await ref
                          .read(dietPlanProvider.notifier)
                          .add(slot, food.id, 1);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          fitSnackBar(
                            content: Text(
                              'Added ${food.name} to ${slot.label}',
                            ),
                          ),
                        );
                    },
                  ),
            ],
          ),
        ] else if (!inDietList && check.fit != DietFit.notForYou) ...[
          const SizedBox(height: Gap.sm),
          Text(
            'This food is not in the diet planner\'s list, so it cannot be '
            'added to a diet meal, but you can log it from Food search.',
            style: text.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: Gap.xs),
          Expanded(child: Text(text, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}
