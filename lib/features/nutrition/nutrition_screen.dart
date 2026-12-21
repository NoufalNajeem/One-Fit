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
import '../../core/utils/food_quantity.dart';
import '../../core/utils/food_search.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/meal_builder.dart';
import '../../core/widgets/macro_intake.dart';
import '../../core/widgets/protein_to_go_card.dart';
import 'barcode_scanner_screen.dart';
import 'diet/diet_tab.dart';
import 'meal_builder_sheet.dart';
import 'online_food_sheet.dart';
import '../../core/utils/haptics.dart';

class NutritionScreen extends ConsumerStatefulWidget {
  const NutritionScreen({super.key});

  @override
  ConsumerState<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends ConsumerState<NutritionScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final FocusNode _searchFocus = FocusNode();
  String _search = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleSearchRequest());
  }

  /// Quick add "Log food": jump to Food search with the keyboard up.
  void _handleSearchRequest() {
    if (!mounted || !ref.read(foodSearchRequestProvider)) return;
    ref.read(foodSearchRequestProvider.notifier).done();
    _tabController.animateTo(1);
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    ref.listen<bool>(foodSearchRequestProvider, (_, next) {
      if (next) _handleSearchRequest();
    });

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
            Tab(text: 'Your diet'),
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
            focusNode: _searchFocus,
          ),
          const DietTab(),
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
    final nextMeal = MealSlot.forHour(DateTime.now().hour);
    final foodsById = {for (final f in allFoods) f.id: f};

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.md,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            remaining >= 0
                                ? '${numFmt.format(remaining)} kcal left'
                                : '${numFmt.format(remaining.abs())} kcal over',
                            style: text.headlineMedium?.copyWith(
                              color: remaining >= 0 ? null : fit.warning,
                            ),
                          ),
                        ),
                        Text(
                          '${numFmt.format(totals.calories.round())} of ${numFmt.format(plan.targetCalories.round())} kcal',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  FilledButton.tonal(
                    onPressed: onOpenSearch,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.plus, size: 18),
                            SizedBox(width: Gap.xs),
                            Text('Add food'),
                          ],
                        ),
                        Text(
                          'Log ${nextMeal.label.toLowerCase()}',
                          style: text.labelSmall,
                        ),
                      ],
                    ),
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
              MacroRingsRow(totals: totals, plan: plan),
            ],
          ),
        ),
        const SizedBox(height: Gap.sm),
        const ProteinToGoCard(),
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
                  avatar: Icon(
                    LucideIcons.utensils,
                    size: 14,
                    color: fit.calories,
                  ),
                  label: Text(combo.name),
                  onPressed: () async {
                    final items = combo.itemIds
                        .map((id) => foodsById[id])
                        .whereType<FoodItem>()
                        .toList();
                    if (items.isEmpty) return;
                    Haptics.light();
                    await ref
                        .read(foodLogProvider.notifier)
                        .logFoodCombo(items: items, mealSlot: combo.mealSlot);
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
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: [
                      FilledButton(
                        onPressed: onOpenSearch,
                        child: Text(
                          'Log ${MealSlot.forHour(DateTime.now().hour).label.toLowerCase()}',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showMealBuilderSheet(context),
                        icon: const Icon(LucideIcons.listPlus, size: 18),
                        label: const Text('Build a meal'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          ...MealSlot.values.map(
            (slot) => _MealSection(
              key: ValueKey(slot),
              slot: slot,
              entries: logs.where((e) => e.mealSlot == slot).toList(),
              onOpenSearch: onOpenSearch,
            ),
          ),
        const SizedBox(height: Gap.sm),
        const _MyDietMealsSection(),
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
      ],
    );
  }
}

/// Meals the person saved in the meal builder: log again in one tap, edit
/// or delete.
///
/// Shows the newest one; the rest fold away behind the arrow.
class _MyDietMealsSection extends ConsumerStatefulWidget {
  const _MyDietMealsSection();

  @override
  ConsumerState<_MyDietMealsSection> createState() =>
      _MyDietMealsSectionState();
}

class _MyDietMealsSectionState extends ConsumerState<_MyDietMealsSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final all = ref.watch(dietPlansProvider);
    final plans = _expanded ? all : all.take(1).toList();
    final hidden = all.length - plans.length;
    final numFmt = NumberFormat.decimalPattern();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('My diet meals', style: text.titleMedium)),
            if (all.length > 1)
              IconButton(
                tooltip: _expanded
                    ? 'Show one diet meal'
                    : 'Show all ${all.length} diet meals',
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  color: colors.onSurfaceVariant,
                ),
              ),
            TextButton.icon(
              onPressed: () => showMealBuilderSheet(context, saveFirst: true),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Create diet meal'),
            ),
          ],
        ),
        if (all.isEmpty)
          Text(
            'Save a meal you eat often, then log it in one tap any day.',
            style: text.bodyMedium,
          )
        else
          for (final plan in plans)
            Card(
              margin: const EdgeInsets.only(bottom: Gap.xs),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Gap.md,
                  Gap.sm,
                  Gap.xs,
                  Gap.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(plan.name, style: text.titleMedium),
                        Text(
                          '${plan.mealSlot.label} · ${plan.items.length} '
                          '${plan.items.length == 1 ? 'food' : 'foods'} · '
                          '${numFmt.format(plan.calories.round())} kcal · '
                          'P ${plan.proteinG.round()} g',
                          style: text.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (MealBuilder.totals(plan.items).hasCompleteProtein)
                          Text(
                            'Complete protein',
                            style: text.labelSmall?.copyWith(
                              color: fit.accentText,
                            ),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        FilledButton.tonal(
                          onPressed: () async {
                            await ref
                                .read(dietPlansProvider.notifier)
                                .logSavedMealPlan(plan);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Logged ${plan.name} to ${plan.mealSlot.label.toLowerCase()}',
                                  ),
                                ),
                              );
                          },
                          child: const Text('Log'),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Edit ${plan.name}',
                          onPressed: () =>
                              showMealBuilderSheet(context, editing: plan),
                          icon: const Icon(LucideIcons.pencil, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Delete ${plan.name}',
                          onPressed: () async {
                            final notifier = ref.read(
                              dietPlansProvider.notifier,
                            );
                            await notifier.deletePlan(plan.id);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text('Deleted ${plan.name}'),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () => notifier.savePlan(plan),
                                  ),
                                ),
                              );
                          },
                          icon: const Icon(LucideIcons.trash2, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        if (hidden > 0)
          TextButton(
            onPressed: () => setState(() => _expanded = true),
            child: Text('Show $hidden more'),
          ),
      ],
    );
  }
}

/// One meal (Breakfast, Lunch...) in the Daily log. Collapsed it is one clean
/// line with the item count and calories; tap it, or the arrow, to see the
/// foods logged in it.
class _MealSection extends ConsumerStatefulWidget {
  const _MealSection({
    super.key,
    required this.slot,
    required this.entries,
    required this.onOpenSearch,
  });

  final MealSlot slot;
  final List<FoodLogEntry> entries;
  final VoidCallback onOpenSearch;

  @override
  ConsumerState<_MealSection> createState() => _MealSectionState();
}

class _MealSectionState extends ConsumerState<_MealSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();
    final entries = widget.entries;
    final kcal = entries.fold<double>(0, (s, e) => s + e.calories).round();
    final label = widget.slot.label;

    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (entries.isEmpty)
          Padding(
            padding: Insets.card,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(label, style: text.titleMedium)),
                TextButton.icon(
                  onPressed: widget.onOpenSearch,
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add food'),
                ),
                IconButton(
                  tooltip: 'Build meal / add multiple',
                  onPressed: () =>
                      showMealBuilderSheet(context, slot: widget.slot),
                  icon: const Icon(LucideIcons.listPlus, size: 20),
                ),
              ],
            ),
          )
        else
          Semantics(
            button: true,
            expanded: _expanded,
            label:
                '$label, ${entries.length} ${entries.length == 1 ? 'item' : 'items'}, ${numFmt.format(kcal)} kilocalories. ${_expanded ? 'Collapse' : 'Expand'}',
            child: ExcludeSemantics(
              child: InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: Insets.card,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: text.titleMedium),
                            Text(
                              '${entries.length} ${entries.length == 1 ? 'item' : 'items'}',
                              style: text.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${numFmt.format(kcal)} kcal',
                        style: text.labelLarge?.copyWith(color: fit.accentText),
                      ),
                      const SizedBox(width: Gap.xs),
                      Icon(
                        _expanded
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (entries.isNotEmpty && _expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.sm),
            child: Column(
              children: [
                const Divider(height: Gap.sm),
                for (final entry in entries) _entryTile(entry),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        showMealBuilderSheet(context, slot: widget.slot),
                    icon: const Icon(LucideIcons.listPlus, size: 16),
                    label: const Text('Build meal / add multiple'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: motionDuration(context, Motion.medium) == Duration.zero
            ? body
            : AnimatedSize(
                duration: motionDuration(context, Motion.medium),
                curve: Motion.emphasized,
                alignment: Alignment.topCenter,
                child: body,
              ),
      ),
    );
  }

  Widget _entryTile(FoodLogEntry entry) {
    final text = context.text;
    final colors = context.colors;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Gap.md),
        color: colors.error.withValues(alpha: 0.16),
        child: Icon(LucideIcons.trash2, color: colors.error),
      ),
      onDismissed: (_) async {
        await ref.read(foodLogProvider.notifier).removeFood(entry.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 5),
              content: Text('Removed ${entry.foodName}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () =>
                    ref.read(foodLogProvider.notifier).restoreEntry(entry),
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
    this.focusNode,
  });

  final FocusNode? focusNode;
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
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.md,
                Gap.lg,
                Gap.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      focusNode: focusNode,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText:
                            'Search foods or Manglish (putt, barotta, meen...)',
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
                    // Tapping the active category again goes back to All.
                    onSelected: (_) => onCategoryChanged(
                      selectedCategory == cat && cat != 'All' ? 'All' : cat,
                    ),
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
                      Center(child: Text('Recent: ', style: text.labelSmall)),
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
                      Center(child: Text('Frequent: ', style: text.labelSmall)),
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
                      Center(child: Text('Popular: ', style: text.labelSmall)),
                      ...popular
                          .take(6)
                          .map(
                            (f) => Padding(
                              padding: const EdgeInsets.only(right: Gap.xs),
                              child: ActionChip(
                                label: Text(f.name.split('(').first.trim()),
                                onPressed: () => _showLogFoodSheet(
                                  context,
                                  ref,
                                  f,
                                  onLogged,
                                ),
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
                            Text(
                              'No matching foods found.',
                              style: text.titleMedium,
                            ),
                            const SizedBox(height: Gap.sm),
                            if (q.length >= 2) ...[
                              FilledButton.icon(
                                onPressed: () => _searchOnline(context, ref, q),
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
                                onPressed: () => _searchOnline(context, ref, q),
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
                                  padding: const EdgeInsets.only(
                                    bottom: Gap.xs,
                                  ),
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
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: Gap.xs,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    colors.surfaceContainerHigh,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      Gap.xs,
                                                    ),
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
                                                bottom: 2,
                                              ),
                                              child: Text(
                                                "${food.name}, matched '${match.matchedAlias}'",
                                                style: text.labelSmall
                                                    ?.copyWith(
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
                                                top: 4,
                                              ),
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
                                        context,
                                        ref,
                                        food,
                                        onLogged,
                                      ),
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
    final saved = await ref
        .read(customFoodsProvider.notifier)
        .saveOnlineFood(food);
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
    final lookup = await ref.read(onlineFoodSourceProvider).lookupBarcode(code);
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

  /// Today's intake after adding [adding], compared with the plan.
  IntakeCheck _intakeAfter(WidgetRef ref, OilAdjustedMacros adding) {
    final totals = ref.read(todayNutritionTotalsProvider);
    return HealthCalculators.checkIntake(
      kcal: totals.calories + adding.calories,
      proteinG: totals.proteinG + adding.proteinG,
      carbsG: totals.carbsG + adding.carbsG,
      fatG: totals.fatG + adding.fatG,
      plan: ref.read(nutritionPlanProvider),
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
    final unit = FoodQuantity.parseUnit(food.servingLabel);
    final weighable = food.servingGrams > 0;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        // The controller lives in the sheet, so it is disposed only after the
        // sheet has finished closing.
        return _ControllerScope(
          initialText: weighable ? FoodQuantity.trim(food.servingGrams) : '',
          builder: (sheetCtx, gramsCtrl) => StatefulBuilder(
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
                          style: text.titleMedium?.copyWith(
                            color: fit.accentText,
                          ),
                        ),
                        const SizedBox(height: Gap.xs),
                        Text(food.note, style: text.bodyMedium),
                        Builder(
                          builder: (_) {
                            final check = _intakeAfter(ref, adjusted);
                            final message = check.message;
                            if (message == null) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: Gap.sm),
                              child: Container(
                                width: double.infinity,
                                padding: Insets.card,
                                decoration: BoxDecoration(
                                  color: fit.warning.withValues(alpha: 0.12),
                                  borderRadius: Radii.inputBorder,
                                ),
                                child: Text(
                                  'This puts you $message. You can still log it.',
                                  style: text.bodyMedium,
                                ),
                              ),
                            );
                          },
                        ),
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
                                onSelected: (_) =>
                                    setSheetState(() => oilLevel = o),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: Gap.md),
                        Text('How much?', style: text.titleMedium),
                        const SizedBox(height: Gap.xxs),
                        Text(
                          '1 serving = ${food.servingLabel}',
                          style: text.labelSmall,
                        ),
                        const SizedBox(height: Gap.xs),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton.filledTonal(
                              iconSize: 28,
                              tooltip: unit != null
                                  ? 'Fewer ${unit.unit}'
                                  : 'Fewer servings',
                              onPressed: servings <= 0.1
                                  ? null
                                  : () => setSheetState(() {
                                      final stepServings = unit != null
                                          ? unit.step / unit.perServing
                                          : 0.5;
                                      servings = (servings - stepServings)
                                          .clamp(0.1, 50.0)
                                          .toDouble();
                                      gramsCtrl.text = FoodQuantity.trim(
                                        servings * food.servingGrams,
                                      );
                                    }),
                              icon: const Icon(LucideIcons.minus),
                            ),
                            const SizedBox(width: Gap.lg),
                            Column(
                              children: [
                                Text(
                                  unit != null
                                      ? FoodQuantity.trim(
                                          servings * unit.perServing,
                                        )
                                      : FoodQuantity.trim(servings),
                                  style: text.displaySmall,
                                ),
                                Text(
                                  unit != null ? unit.unit : 'servings',
                                  style: text.labelSmall,
                                ),
                              ],
                            ),
                            const SizedBox(width: Gap.lg),
                            IconButton.filledTonal(
                              iconSize: 28,
                              tooltip: unit != null
                                  ? 'More ${unit.unit}'
                                  : 'More servings',
                              onPressed: servings >= 50
                                  ? null
                                  : () => setSheetState(() {
                                      final stepServings = unit != null
                                          ? unit.step / unit.perServing
                                          : 0.5;
                                      servings = (servings + stepServings)
                                          .clamp(0.1, 50.0)
                                          .toDouble();
                                      gramsCtrl.text = FoodQuantity.trim(
                                        servings * food.servingGrams,
                                      );
                                    }),
                              icon: const Icon(LucideIcons.plus),
                            ),
                          ],
                        ),
                        if (unit != null)
                          Center(
                            child: Text(
                              '= ${FoodQuantity.trim(servings)} '
                              '${servings == 1 ? 'serving' : 'servings'}',
                              style: text.labelSmall,
                            ),
                          ),
                        const SizedBox(height: Gap.sm),
                        Wrap(
                          spacing: Gap.xs,
                          children: [
                            for (final q in const [0.5, 1.0, 1.5, 2.0, 3.0])
                              ChoiceChip(
                                label: Text(
                                  q == 0.5 ? '1/2' : FoodQuantity.trim(q),
                                ),
                                selected: servings == q,
                                onSelected: (_) => setSheetState(() {
                                  servings = q;
                                  gramsCtrl.text = FoodQuantity.trim(
                                    servings * food.servingGrams,
                                  );
                                }),
                              ),
                          ],
                        ),
                        if (weighable) ...[
                          const SizedBox(height: Gap.sm),
                          TextField(
                            controller: gramsCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Or type the weight',
                              suffixText: 'g',
                            ),
                            onChanged: (t) {
                              final g = double.tryParse(
                                t.trim().replaceAll(',', '.'),
                              );
                              final next = g == null
                                  ? null
                                  : FoodQuantity.servingsForGrams(
                                      g,
                                      food.servingGrams,
                                    );
                              if (next != null) {
                                setSheetState(() => servings = next);
                              }
                            },
                          ),
                        ],
                        const SizedBox(height: Gap.lg),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () async {
                              Haptics.light();
                              final overMessage = _intakeAfter(
                                ref,
                                adjusted,
                              ).message;
                              await ref
                                  .read(foodLogProvider.notifier)
                                  .logFood(
                                    food: food,
                                    mealSlot: slot,
                                    servings: servings,
                                    oilLevel: food.supportsOilLevel
                                        ? oilLevel
                                        : null,
                                  );
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                              onLogged();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      overMessage == null
                                          ? 'Food logged'
                                          : 'Food logged. You are $overMessage.',
                                    ),
                                  ),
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
          ),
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
      goalPace: GoalPace.fitFor(
        _goal ?? profile.goalType,
        _pace ?? profile.goalPace,
      ),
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
                    children: GoalPace.optionsFor(draft.goalType).map((p) {
                      return ChoiceChip(
                        label: Text(p.labelFor(draft.goalType)),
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
                  _CalcStat(
                    'Protein',
                    '${plan.proteinGrams.round()} g',
                    highlight: fit.protein,
                  ),
                  _CalcStat(
                    'Carbs',
                    '${plan.carbsGrams.round()} g',
                    highlight: fit.carbs,
                  ),
                  _CalcStat(
                    'Fat',
                    '${plan.fatGrams.round()} g',
                    highlight: fit.fat,
                  ),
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

/// Creates a [TextEditingController] and disposes it with the widget.
class _ControllerScope extends StatefulWidget {
  const _ControllerScope({required this.initialText, required this.builder});

  final String initialText;
  final Widget Function(BuildContext context, TextEditingController controller)
  builder;

  @override
  State<_ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<_ControllerScope> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
