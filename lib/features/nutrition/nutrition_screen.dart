import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/online_food_service.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/food_search.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/widgets/progress_ring.dart';
import '../../core/widgets/protein_details_sheet.dart';
import 'barcode_scanner_screen.dart';
import 'online_food_sheet.dart';

class NutritionScreen extends ConsumerStatefulWidget {
  const NutritionScreen({super.key});

  @override
  ConsumerState<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends ConsumerState<NutritionScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _search = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nutrition'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: colors.primary,
          labelColor: fit.accentText,
          unselectedLabelColor: colors.onSurfaceVariant,
          tabs: const [
            Tab(text: 'Daily log'),
            Tab(text: 'Food search'),
            Tab(text: 'Calculator'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _DailyLogTab(onOpenSearch: () => _tabController.animateTo(1)),
          _FoodSearchTab(
            search: _search,
            selectedCategory: _selectedCategory,
            onSearchChanged: (v) => setState(() => _search = v),
            onCategoryChanged: (v) => setState(() => _selectedCategory = v),
            onLogged: () => _tabController.animateTo(0),
          ),
          const _CalculatorTab(),
        ],
      ),
    );
  }
}

class _DailyLogTab extends ConsumerWidget {
  const _DailyLogTab({required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final totals = ref.watch(todayNutritionTotalsProvider);
    final logs = ref.watch(foodLogProvider);
    final allFoods = ref.watch(allFoodsProvider).value ?? const [];
    final completeSummary = ref.watch(completeProteinSummaryProvider);
    final remaining = (plan.targetCalories - totals.calories).round();
    final ratio = (totals.calories / plan.targetCalories).clamp(0.0, 1.0);
    final pPlan = plan.proteinPlan;
    final remainingProtein = math.max(0.0, pPlan.targetGrams - totals.proteinG);
    final proteinSuggestions = HealthCalculators.suggestProteinGapFoods(
      remainingProteinG: remainingProtein,
      foods: allFoods,
      cuisine: profile.cuisinePreference,
    );
    final foodsById = {for (final f in allFoods) f.id: f};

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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          remaining >= 0
                              ? '${numFmt.format(remaining)} kcal left'
                              : '${numFmt.format(remaining.abs())} kcal over',
                          style: text.headlineMedium?.copyWith(
                            color: remaining >= 0 ? null : fit.warning,
                          ),
                        ),
                        Text(
                          '${numFmt.format(totals.calories.round())} of ${numFmt.format(plan.targetCalories.round())} kcal',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed: onOpenSearch,
                      icon: const Icon(LucideIcons.plus, size: 18),
                      label: const Text('Add food'),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Gap.xxs),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    backgroundColor: fit.ringTrack,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      remaining >= 0 ? fit.calories : fit.warning,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MacroMiniRing(
                      label: 'Protein',
                      grams: totals.proteinG,
                      targetGrams: plan.proteinGrams,
                      color: fit.protein,
                    ),
                    _MacroMiniRing(
                      label: 'Carbs',
                      grams: totals.carbsG,
                      targetGrams: plan.carbsGrams,
                      color: fit.carbs,
                    ),
                    _MacroMiniRing(
                      label: 'Fat',
                      grams: totals.fatG,
                      targetGrams: plan.fatGrams,
                      color: fit.fat,
                    ),
                  ],
                ),
                const Divider(height: Gap.lg),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Protein goal: ${pPlan.targetGrams.round()} g a day (range ${pPlan.minGrams.round()}–${pPlan.maxGrams.round()} g)',
                            style: text.labelLarge,
                          ),
                          const SizedBox(height: Gap.xxs),
                          Text(
                            remainingProtein > 1
                                ? '${remainingProtein.round()} g protein to go today'
                                : 'Protein target reached today',
                            style: text.bodyMedium?.copyWith(
                              color: remainingProtein > 1
                                  ? fit.accentText
                                  : fit.steps,
                            ),
                          ),
                        ],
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
                      child: const Text('Why this number'),
                    ),
                  ],
                ),
                if (remainingProtein > 2 && proteinSuggestions.isNotEmpty) ...[
                  const SizedBox(height: Gap.xs),
                  Text('Close the gap:', style: text.labelSmall),
                  const SizedBox(height: Gap.xxs),
                  Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: proteinSuggestions.map((item) {
                      return ActionChip(
                        avatar: Icon(LucideIcons.plus, size: 14, color: fit.protein),
                        label: Text(
                          '${item.name.split('(').first.trim()} (+${item.proteinG.round()}g)',
                        ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await ref.read(foodLogProvider.notifier).logFood(
                                food: item,
                                mealSlot: MealSlot.forHour(DateTime.now().hour),
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Added ${item.name}')),
                          );
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (completeSummary.totalLoggedMeals > 0) ...[
          const SizedBox(height: Gap.sm),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: fit.protein.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.award,
                      color: fit.protein,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Complete protein today: ${completeSummary.mealsWithCompleteProtein} of ${completeSummary.totalLoggedMeals} meals',
                          style: text.titleMedium,
                        ),
                        const SizedBox(height: Gap.xxs),
                        Text(
                          completeSummary.slotsMissingComplete.isEmpty
                              ? 'Every logged meal today includes complete or complementary amino acids.'
                              : '${completeSummary.slotsMissingComplete.first.label} had no complete protein yet — try adding an egg, curd, fish, soya chunks, or a cereal + legume pair.',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (profile.cuisinePreference == CuisinePreference.kerala &&
            foodsById.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text('Kerala quick combos', style: text.titleMedium),
          const SizedBox(height: Gap.xs),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: keralaFoodCombos.length,
              separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
              itemBuilder: (_, idx) {
                final combo = keralaFoodCombos[idx];
                return ActionChip(
                  avatar: Icon(LucideIcons.utensils, size: 14, color: fit.calories),
                  label: Text(combo.name),
                  onPressed: () async {
                    final items = combo.itemIds
                        .map((id) => foodsById[id])
                        .whereType<FoodItem>()
                        .toList();
                    if (items.isEmpty) return;
                    HapticFeedback.lightImpact();
                    await ref.read(foodLogProvider.notifier).logFoodCombo(
                          items: items,
                          mealSlot: combo.mealSlot,
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Logged ${combo.name} (${items.length} items to ${combo.mealSlot.label})',
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        if (logs.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Gap.xl),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: fit.calories.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.utensils,
                      size: 28,
                      color: fit.calories,
                    ),
                  ),
                  const SizedBox(height: Gap.md),
                  Text('No meals logged yet today.', style: text.titleMedium),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'Search 200+ foods or add a custom meal.',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Gap.md),
                  FilledButton(
                    onPressed: onOpenSearch,
                    child: Text(
                      'Log ${MealSlot.forHour(DateTime.now().hour).label.toLowerCase()}',
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...MealSlot.values.map((slot) {
            final slotLogs = logs.where((e) => e.mealSlot == slot).toList();
            final slotKcal =
                slotLogs.fold<double>(0, (s, e) => s + e.calories).round();
            return Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Card(
                child: AnimatedSize(
                  duration: motionDuration(context, Motion.medium),
                  curve: Motion.emphasized,
                  child: Padding(
                    padding: Insets.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(slot.label, style: text.titleMedium),
                            if (slotLogs.isEmpty)
                              TextButton.icon(
                                onPressed: onOpenSearch,
                                icon: const Icon(LucideIcons.plus, size: 16),
                                label: const Text('Add food'),
                              )
                            else
                              Text(
                                '${numFmt.format(slotKcal)} kcal',
                                style: text.labelLarge
                                    ?.copyWith(color: fit.accentText),
                              ),
                          ],
                        ),
                        if (slotLogs.isNotEmpty) ...[
                          const Divider(height: Gap.md),
                          ...slotLogs.map(
                            (entry) => Dismissible(
                              key: ValueKey(entry.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: Gap.md),
                                color: colors.error.withValues(alpha: 0.16),
                                child: Icon(
                                  LucideIcons.trash2,
                                  color: colors.error,
                                ),
                              ),
                              onDismissed: (_) async {
                                await ref
                                    .read(foodLogProvider.notifier)
                                    .removeFood(entry.id);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context)
                                  ..clearSnackBars()
                                  ..showSnackBar(
                                    SnackBar(
                                      duration: const Duration(seconds: 5),
                                      content: Text('Removed ${entry.foodName}'),
                                      action: SnackBarAction(
                                        label: 'Undo',
                                        onPressed: () => ref
                                            .read(foodLogProvider.notifier)
                                            .restoreEntry(entry),
                                      ),
                                    ),
                                  );
                              },
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  '${entry.foodName} (${entry.servings.toStringAsFixed(entry.servings == entry.servings.roundToDouble() ? 0 : 1)}x)',
                                  style: text.bodyLarge,
                                ),
                                subtitle: Text(
                                  '${entry.calories.round()} kcal — P ${entry.proteinG.round()} g, C ${entry.carbsG.round()} g, F ${entry.fatG.round()} g',
                                  style: text.bodyMedium,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _MacroMiniRing extends StatelessWidget {
  const _MacroMiniRing({
    required this.label,
    required this.grams,
    required this.targetGrams,
    required this.color,
  });

  final String label;
  final double grams;
  final double targetGrams;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = targetGrams <= 0 ? 0.0 : (grams / targetGrams).clamp(0.0, 1.0);
    return Column(
      children: [
        ExcludeSemantics(
          child: ProgressRing(
            progress: ratio,
            color: color,
            trackColor: context.fit.ringTrack,
            stroke: 6,
            size: 56,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${grams.round()}g',
                style: context.text.labelLarge,
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.xxs),
        Semantics(
          label: label,
          value: '${grams.round()} of ${targetGrams.round()} grams',
          child: ExcludeSemantics(
            child: Text(
              label,
              style: context.text.labelLarge,
            ),
          ),
        ),
      ],
    );
  }
}

class _FoodSearchTab extends ConsumerWidget {
  const _FoodSearchTab({
    required this.search,
    required this.selectedCategory,
    required this.onSearchChanged,
    required this.onCategoryChanged,
    required this.onLogged,
  });

  final String search;
  final String selectedCategory;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onCategoryChanged;
  final VoidCallback onLogged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foodsAsync = ref.watch(allFoodsProvider);
    final recent = ref.watch(recentFoodsProvider);
    final frequent = ref.watch(frequentFoodsProvider);
    final popular = ref.watch(popularFoodsProvider);
    final fit = context.fit;
    final text = context.text;
    final colors = context.colors;

    return foodsAsync.when(
      loading: () => _buildLoadingSkeleton(context),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load food catalog.', style: text.titleMedium),
              const SizedBox(height: Gap.sm),
              FilledButton.tonal(
                onPressed: () => ref.invalidate(bundledFoodsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (allFoods) {
        final categories = <String>{
          'All',
          ...allFoods.map((f) => f.category),
        }.toList();

        final q = search.trim();
        final pref = ref.watch(
          userProfileProvider.select((p) => p.cuisinePreference),
        );
        final matches = searchFoods(
          foods: allFoods,
          query: q,
          selectedCategory: selectedCategory,
          cuisinePreference: pref,
        );

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xs),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search foods or Manglish (putt, barotta, meen...)',
                        prefixIcon: Icon(LucideIcons.search),
                      ),
                      onChanged: onSearchChanged,
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                  IconButton.filledTonal(
                    tooltip: 'Scan barcode',
                    onPressed: () => _scanBarcode(context, ref),
                    icon: const Icon(LucideIcons.scanBarcode),
                  ),
                  const SizedBox(width: Gap.xxs),
                  IconButton.filledTonal(
                    tooltip: 'Create custom food',
                    onPressed: () => _showCustomFoodSheet(context, ref),
                    icon: const Icon(LucideIcons.plus),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: Insets.screen,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
                itemBuilder: (_, i) {
                  final cat = categories[i];
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selectedCategory == cat,
                    onSelected: (_) => onCategoryChanged(cat),
                  );
                },
              ),
            ),
            if (q.isEmpty &&
                (recent.isNotEmpty ||
                    frequent.isNotEmpty ||
                    popular.isNotEmpty))
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.lg,
                    vertical: Gap.xxs,
                  ),
                  children: [
                    if (recent.isNotEmpty) ...[
                      Center(
                        child: Text('Recent: ', style: text.labelSmall),
                      ),
                      ...recent.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ActionChip(
                            label: Text(f.name.split(',').first),
                            onPressed: () =>
                                _showLogFoodSheet(context, ref, f, onLogged),
                          ),
                        ),
                      ),
                    ],
                    if (frequent.isNotEmpty) ...[
                      Center(
                        child: Text('Frequent: ', style: text.labelSmall),
                      ),
                      ...frequent.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ActionChip(
                            label: Text(f.name.split(',').first),
                            onPressed: () =>
                                _showLogFoodSheet(context, ref, f, onLogged),
                          ),
                        ),
                      ),
                    ],
                    if (popular.isNotEmpty) ...[
                      Center(
                        child: Text('Popular: ', style: text.labelSmall),
                      ),
                      ...popular.take(6).map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ActionChip(
                            label: Text(f.name.split('(').first.trim()),
                            onPressed: () =>
                                _showLogFoodSheet(context, ref, f, onLogged),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: Gap.xs),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Gap.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('No matching foods found.',
                                style: text.titleMedium),
                            const SizedBox(height: Gap.sm),
                            if (q.length >= 2) ...[
                              FilledButton.icon(
                                onPressed: () =>
                                    _searchOnline(context, ref, q),
                                icon: const Icon(LucideIcons.globe, size: 18),
                                label: Text("Search online for '$q'"),
                              ),
                              const SizedBox(height: Gap.xs),
                            ],
                            FilledButton.tonal(
                              onPressed: () => _showCustomFoodSheet(
                                context,
                                ref,
                                initialName: q,
                              ),
                              child: Text(
                                q.isEmpty
                                    ? 'Create custom food'
                                    : "Create custom food '$q'",
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : AnimationLimiter(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.lg,
                          Gap.xxs,
                          Gap.lg,
                          Gap.huge + Gap.xl,
                        ),
                        itemCount: matches.length + (q.length >= 2 ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == matches.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: Gap.xs),
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    _searchOnline(context, ref, q),
                                icon: const Icon(LucideIcons.globe, size: 18),
                                label: const Text('Not here? Search online'),
                              ),
                            );
                          }
                          final match = matches[index];
                          final food = match.food;
                          return AnimationConfiguration.staggeredList(
                            position: index,
                            duration: motionDuration(context, Motion.medium),
                            delay: motionDuration(context, Motion.stagger),
                            child: SlideAnimation(
                              verticalOffset: 16,
                              curve: Motion.emphasizedDecelerate,
                              child: FadeInAnimation(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: Gap.xs),
                                  child: Card(
                                    child: ListTile(
                                      contentPadding: Insets.card,
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              food.name,
                                              style: text.titleMedium,
                                            ),
                                          ),
                                          if (food.approximate) ...[
                                            const SizedBox(width: Gap.xxs),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: Gap.xs,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: colors.surfaceContainerHigh,
                                                borderRadius:
                                                    BorderRadius.circular(Gap.xs),
                                              ),
                                              child: Text(
                                                'approx.',
                                                style: text.labelSmall,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (match.matchedAlias != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 2),
                                              child: Text(
                                                "${food.name}, matched '${match.matchedAlias}'",
                                                style: text.labelSmall?.copyWith(
                                                  color: fit.accentText,
                                                ),
                                              ),
                                            ),
                                          Text(
                                            '${food.servingLabel} — ${food.calories.round()} kcal, '
                                            'P ${food.proteinG.round()} g, C ${food.carbsG.round()} g, F ${food.fatG.round()} g',
                                            style: text.bodyMedium,
                                          ),
                                          if (food.isCompleteProtein ||
                                              food.proteinQuality ==
                                                  ProteinQuality.complementary)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 4),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    LucideIcons.award,
                                                    size: 13,
                                                    color: fit.protein,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    food.proteinQuality.label,
                                                    style: text.labelSmall
                                                        ?.copyWith(
                                                      color: fit.protein,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          const SizedBox(height: 2),
                                          Text(
                                            food.note,
                                            style: text.bodyMedium,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                      trailing: Icon(
                                        LucideIcons.plusCircle,
                                        color: colors.primary,
                                      ),
                                      onTap: () => _showLogFoodSheet(
                                          context, ref, food, onLogged),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLoadingSkeleton(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = context.colors;
    return ListView.builder(
      padding: const EdgeInsets.all(Gap.lg),
      itemCount: 5,
      itemBuilder: (_, _) {
        final box = Container(
          height: 88,
          margin: const EdgeInsets.only(bottom: Gap.sm),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: Radii.cardBorder,
          ),
        );
        return reduce
            ? box
            : box.animate(onPlay: (c) => c.repeat()).shimmer(duration: 1200.ms);
      },
    );
  }

  /// Saves the online food on this phone, then opens the normal log sheet.
  Future<void> _saveAndLog(
    BuildContext context,
    WidgetRef ref,
    FoodItem food,
  ) async {
    final saved =
        await ref.read(customFoodsProvider.notifier).saveOnlineFood(food);
    if (!context.mounted) return;
    await _showLogFoodSheet(context, ref, saved, onLogged);
  }

  Future<void> _searchOnline(
    BuildContext context,
    WidgetRef ref,
    String query,
  ) async {
    final picked = await showOnlineFoodSearchSheet(context, query: query);
    if (picked == null || !context.mounted) return;
    await _saveAndLog(context, ref, picked);
  }

  Future<void> _scanBarcode(BuildContext context, WidgetRef ref) async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || !context.mounted) return;

    // A product scanned before is already saved on this phone.
    final known = ref
        .read(customFoodsProvider)
        .where((f) => f.id == 'off_$code')
        .firstOrNull;
    if (known != null) {
      await _showLogFoodSheet(context, ref, known, onLogged);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 20),
          content: Text('Looking up barcode...'),
        ),
      );
    final lookup =
        await ref.read(onlineFoodSourceProvider).lookupBarcode(code);
    messenger.clearSnackBars();
    if (!context.mounted) return;

    if (lookup.status == OnlineStatus.found && lookup.first != null) {
      await _saveAndLog(context, ref, lookup.first!.food);
      return;
    }
    if (lookup.status == OnlineStatus.notFound) {
      final create = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Product not found'),
          content: Text(
            'Barcode $code is not in Open Food Facts yet. You can add the '
            'numbers from the pack as a custom food.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create custom food'),
            ),
          ],
        ),
      );
      if (create == true && context.mounted) {
        await _showCustomFoodSheet(context, ref);
      }
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(onlineStatusMessage(lookup.status))),
    );
  }

  Future<void> _showLogFoodSheet(
    BuildContext context,
    WidgetRef ref,
    FoodItem food,
    VoidCallback onLogged,
  ) async {
    var slot = MealSlot.forHour(DateTime.now().hour);
    var servings = 1.0;
    var oilLevel = OilLevel.normal;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final text = ctx.text;
            final fit = ctx.fit;
            final adjusted = HealthCalculators.applyOilLevel(
              food,
              oilLevel,
              servings: servings,
            );
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(food.name, style: text.headlineMedium),
                      const SizedBox(height: Gap.xxs),
                      Text(
                        '${food.servingLabel} — ${adjusted.calories.round()} kcal (P ${adjusted.proteinG.round()}g, C ${adjusted.carbsG.round()}g, F ${adjusted.fatG.round()}g)',
                        style: text.titleMedium?.copyWith(color: fit.accentText),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(food.note, style: text.bodyMedium),
                      const SizedBox(height: Gap.md),
                      Text('Meal', style: text.titleMedium),
                      const SizedBox(height: Gap.xs),
                      Wrap(
                        spacing: Gap.xs,
                        children: MealSlot.values.map((m) {
                          return ChoiceChip(
                            label: Text(m.label),
                            selected: slot == m,
                            onSelected: (_) => setSheetState(() => slot = m),
                          );
                        }).toList(),
                      ),
                      if (food.supportsOilLevel) ...[
                        const SizedBox(height: Gap.md),
                        Text('Cooking oil level', style: text.titleMedium),
                        const SizedBox(height: Gap.xxs),
                        Text(
                          'Adjusts ~40 kcal per tsp of coconut oil',
                          style: text.bodyMedium,
                        ),
                        const SizedBox(height: Gap.xs),
                        Wrap(
                          spacing: Gap.xs,
                          children: OilLevel.values.map((o) {
                            return ChoiceChip(
                              label: Text(o.label),
                              selected: oilLevel == o,
                              onSelected: (_) => setSheetState(() => oilLevel = o),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: Gap.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: FilledButton.tonal(
                              onPressed: servings <= 0.5
                                  ? null
                                  : () => setSheetState(() => servings -= 0.5),
                              style: FilledButton.styleFrom(
                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                              ),
                              child: const Icon(LucideIcons.minus,
                                  semanticLabel: 'Decrease servings'),
                            ),
                          ),
                          const SizedBox(width: Gap.lg),
                          Column(
                            children: [
                              Text(
                                servings.toStringAsFixed(1),
                                style: text.displaySmall,
                              ),
                              Text('servings', style: text.labelSmall),
                            ],
                          ),
                          const SizedBox(width: Gap.lg),
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: FilledButton.tonal(
                              onPressed: servings >= 8.0
                                  ? null
                                  : () => setSheetState(() => servings += 0.5),
                              style: FilledButton.styleFrom(
                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                              ),
                              child: const Icon(LucideIcons.plus,
                                  semanticLabel: 'Increase servings'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () async {
                            HapticFeedback.lightImpact();
                            await ref.read(foodLogProvider.notifier).logFood(
                                  food: food,
                                  mealSlot: slot,
                                  servings: servings,
                                  oilLevel: food.supportsOilLevel ? oilLevel : null,
                                );
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            onLogged();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Food logged')),
                              );
                            }
                          },
                          child: const Text('Log food'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCustomFoodSheet(
    BuildContext context,
    WidgetRef ref, {
    String initialName = '',
  }) async {
    final nameCtrl = TextEditingController(text: initialName);
    final aliasesCtrl = TextEditingController();
    final servingCtrl = TextEditingController(text: '1 serving');
    final kcalCtrl = TextEditingController();
    final pCtrl = TextEditingController();
    final cCtrl = TextEditingController();
    final fCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            Gap.lg,
            0,
            Gap.lg,
            MediaQuery.of(sheetCtx).viewInsets.bottom + Gap.lg,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Custom food', style: sheetCtx.text.headlineMedium),
                const SizedBox(height: Gap.md),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Food name'),
                ),
                const SizedBox(height: Gap.sm),
                TextField(
                  controller: aliasesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Search aliases (optional)',
                    hintText: 'e.g. barotta, putt, kadla',
                  ),
                ),
                const SizedBox(height: Gap.sm),
                TextField(
                  controller: servingCtrl,
                  decoration: const InputDecoration(labelText: 'Serving size'),
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: kcalCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Calories',
                          suffixText: 'kcal',
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: TextField(
                        controller: pCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Protein',
                          suffixText: 'g',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Carbs',
                          suffixText: 'g',
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: TextField(
                        controller: fCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Fat',
                          suffixText: 'g',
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
                      final name = nameCtrl.text.trim();
                      final kcal = double.tryParse(kcalCtrl.text.trim()) ?? 0;
                      if (name.isEmpty || kcal <= 0) return;
                      final parsedAliases = aliasesCtrl.text
                          .split(',')
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList();
                      final item = FoodItem(
                        id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
                        name: name,
                        category: 'Custom',
                        servingLabel: servingCtrl.text.trim().isEmpty
                            ? '1 serving'
                            : servingCtrl.text.trim(),
                        servingGrams: 100,
                        calories: kcal,
                        proteinG: double.tryParse(pCtrl.text.trim()) ?? 0,
                        carbsG: double.tryParse(cCtrl.text.trim()) ?? 0,
                        fatG: double.tryParse(fCtrl.text.trim()) ?? 0,
                        note: 'Custom food added by you.',
                        isCustom: true,
                        aliases: parsedAliases,
                      );
                      await ref
                          .read(customFoodsProvider.notifier)
                          .addCustomFood(item);
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    },
                    child: const Text('Save custom food'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    nameCtrl.dispose();
    aliasesCtrl.dispose();
    servingCtrl.dispose();
    kcalCtrl.dispose();
    pCtrl.dispose();
    cCtrl.dispose();
    fCtrl.dispose();
  }
}

class _CalculatorTab extends ConsumerStatefulWidget {
  const _CalculatorTab();

  @override
  ConsumerState<_CalculatorTab> createState() => _CalculatorTabState();
}

class _CalculatorTabState extends ConsumerState<_CalculatorTab> {
  GoalType? _goal;
  GoalPace? _pace;
  ActivityLevel? _activity;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final draft = profile.copyWith(
      goalType: _goal ?? profile.goalType,
      goalPace: _pace ?? profile.goalPace,
      activityLevel: _activity ?? profile.activityLevel,
    );
    final plan = HealthCalculators.buildNutritionPlan(draft);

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
                Text('Mifflin-St Jeor planner', style: text.titleMedium),
                const SizedBox(height: Gap.sm),
                Text('Activity level', style: text.labelSmall),
                const SizedBox(height: Gap.xs),
                Wrap(
                  spacing: Gap.xs,
                  runSpacing: Gap.xs,
                  children: ActivityLevel.values.map((level) {
                    return ChoiceChip(
                      label: Text(level.label),
                      selected: draft.activityLevel == level,
                      onSelected: (_) => setState(() => _activity = level),
                    );
                  }).toList(),
                ),
                const SizedBox(height: Gap.md),
                Text('Goal', style: text.labelSmall),
                const SizedBox(height: Gap.xs),
                Wrap(
                  spacing: Gap.xs,
                  runSpacing: Gap.xs,
                  children: GoalType.values.map((g) {
                    return ChoiceChip(
                      label: Text(g.label),
                      selected: draft.goalType == g,
                      onSelected: (_) => setState(() => _goal = g),
                    );
                  }).toList(),
                ),
                if (draft.goalType != GoalType.maintain) ...[
                  const SizedBox(height: Gap.md),
                  Text('Pace', style: text.labelSmall),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: GoalPace.values.map((p) {
                      return ChoiceChip(
                        label: Text(p.label),
                        selected: draft.goalPace == p,
                        onSelected: (_) => setState(() => _pace = p),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Container(
          padding: Insets.heroCard,
          decoration: BoxDecoration(
            gradient: fit.heroGradient,
            borderRadius: Radii.heroBorder,
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CalcStat('BMR', '${numFmt.format(plan.bmr.round())} kcal'),
                  _CalcStat('TDEE', '${numFmt.format(plan.tdee.round())} kcal'),
                  _CalcStat(
                    'Target',
                    '${numFmt.format(plan.targetCalories.round())} kcal',
                    highlight: fit.accentText,
                  ),
                ],
              ),
              const Divider(height: Gap.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CalcStat('Protein', '${plan.proteinGrams.round()} g',
                      highlight: fit.protein),
                  _CalcStat('Carbs', '${plan.carbsGrams.round()} g',
                      highlight: fit.carbs),
                  _CalcStat('Fat', '${plan.fatGrams.round()} g',
                      highlight: fit.fat),
                ],
              ),
              const SizedBox(height: Gap.xs),
              Text(
                'Protein range: ${plan.proteinPlan.minGrams.round()}–${plan.proteinPlan.maxGrams.round()} g/day (${plan.proteinPlan.reason})',
                style: text.bodyMedium,
              ),
              if (plan.deficitCapped) ...[
                const SizedBox(height: Gap.sm),
                Text(
                  'Deficit capped at 25% of TDEE / safe calorie floor.',
                  style: text.bodyMedium?.copyWith(color: fit.accentText),
                ),
              ],
              const SizedBox(height: Gap.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    await ref
                        .read(userProfileProvider.notifier)
                        .updateProfile(draft);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nutrition target saved')),
                      );
                    }
                  },
                  child: const Text('Apply target'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CalcStat extends StatelessWidget {
  const _CalcStat(this.label, this.value, {this.highlight});

  final String label;
  final String value;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelSmall),
        const SizedBox(height: Gap.xxs),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(color: highlight),
        ),
      ],
    );
  }
}
