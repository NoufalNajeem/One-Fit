import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/tab_request_listener.dart';
import '../../core/utils/coach_hello.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/diet_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/online_food_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/food_quantity.dart';
import '../../core/utils/food_search.dart';
import '../../core/models/diet_models.dart';
import '../../core/utils/diet_compatibility.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/profile_edit.dart';
import 'food_type_dialog.dart';
import '../../core/utils/meal_builder.dart';
import '../../core/widgets/macro_intake.dart';
import '../../core/widgets/protein_to_go_card.dart';
import 'barcode_scanner_screen.dart';
import 'diet/diet_tab.dart';
import 'log_food_sheet.dart';
import 'meal_builder_sheet.dart';
import 'online_food_sheet.dart';
import '../coach/coach_sheet.dart';
import '../../core/widgets/undo_snack_bar.dart';
import '../tour/app_tour.dart';

export 'log_food_sheet.dart' show showLogFoodSheet, showEditFoodLogSheet;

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleSearchRequest();
      // First visit after setup: veg or non-veg?
      if (mounted) maybeAskFoodType(context, ref);
    });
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

    return TabRequestListener(
      tab: 1,
      controller: _tabController,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nutrition'),
          actions: const [
            CoachButton(page: CoachPage.nutrition),
            SizedBox(width: Gap.sm),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: colors.primary,
            labelColor: fit.accentText,
            unselectedLabelColor: colors.onSurfaceVariant,
            tabs: const [
              TourTarget(
                id: 'nutrition_log',
                child: Tab(text: 'Daily log'),
              ),
              TourTarget(
                id: 'nutrition_search',
                child: Tab(text: 'Food search'),
              ),
              TourTarget(
                id: 'nutrition_diet',
                child: Tab(text: 'Your diet'),
              ),
              TourTarget(
                id: 'nutrition_calculator',
                child: Tab(text: 'Calculator'),
              ),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _DailyLogTab(
              onOpenSearch: () => _tabController.animateTo(1),
              onOpenDiet: () => _tabController.animateTo(2),
            ),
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
      ),
    );
  }
}

class _DailyLogTab extends ConsumerWidget {
  const _DailyLogTab({required this.onOpenSearch, required this.onOpenDiet});

  final VoidCallback onOpenSearch;

  /// Opens the Your diet tab.
  final VoidCallback onOpenDiet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final plan = ref.watch(nutritionPlanProvider);
    final viewedDay = ref.watch(foodLogDayProvider);
    final isToday = viewedDay == null;
    final logs = ref.watch(
      dayFoodLogProvider(FitStorage.dateKey(viewedDay ?? DateTime.now())),
    );
    final totals = totalsOf(logs);
    final recent = ref.watch(recentFoodsProvider);
    final completeSummary = ref.watch(completeProteinSummaryProvider);
    final remaining = (plan.targetCalories - totals.calories).round();
    final ratio = (totals.calories / plan.targetCalories).clamp(0.0, 1.0);
    final nextMeal = MealSlot.forHour(DateTime.now().hour);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.md,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        const _DaySwitcher(),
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
                  // The main action on this page: solid orange, so it stands out.
                  TourTarget(
                    id: 'nutrition_add',
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Gap.md,
                          vertical: Gap.sm,
                        ),
                      ),
                      onPressed: onOpenSearch,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.circlePlus, size: 20),
                              const SizedBox(width: Gap.xs),
                              Text(
                                'Add food',
                                style: text.titleSmall?.copyWith(
                                  color: colors.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            isToday
                                ? 'Log ${nextMeal.label.toLowerCase()}'
                                : 'To ${DateFormat('d MMM').format(viewedDay)}',
                            style: text.labelSmall?.copyWith(
                              color: colors.onPrimary.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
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
        // Where to log: a clear start for the food list below.
        const SizedBox(height: Gap.lg),
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fit.calories.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.utensils, size: 20, color: fit.calories),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? 'Log what you eat today'
                        : 'Log what you ate on ${DateFormat.MMMEd().format(viewedDay)}',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Add food to each meal below, or tap a recent food. Your rings fill as you log.',
                    style: text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // Foods you logged before, one tap away (replaces fixed combos).
        if (recent.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text('Recent foods', style: text.titleSmall),
          const SizedBox(height: Gap.xs),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
              itemBuilder: (_, idx) {
                final food = recent[idx];
                return ActionChip(
                  avatar: Icon(
                    LucideIcons.history,
                    size: 14,
                    color: fit.calories,
                  ),
                  label: Text(food.name.split(',').first.split(' (').first),
                  onPressed: () => showLogFoodSheet(context, ref, food, () {}),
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
                  Text(
                    isToday
                        ? 'No meals logged yet today.'
                        : 'Nothing logged on this day.',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(
                    isToday ? 'Search 300+ foods or add a custom meal.' : 'Forgot to log? Add food here and it goes to this day.',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Gap.md),
                  // Same height and width for both, side by side.
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: onOpenSearch,
                          icon: const Icon(LucideIcons.plus, size: 18),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              isToday
                                  ? 'Log ${MealSlot.forHour(DateTime.now().hour).label.toLowerCase()}'
                                  : 'Add food',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: () => showMealBuilderSheet(context),
                          icon: const Icon(LucideIcons.listPlus, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Build a meal'),
                          ),
                        ),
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
        if (logs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Row(
              children: [
                Icon(
                  LucideIcons.hand,
                  size: 14,
                  color: context.colors.onSurfaceVariant,
                ),
                const SizedBox(width: Gap.xxs),
                Expanded(
                  child: Text(
                    'Open a meal, then tap a food to change it or swipe it '
                    'left to delete.',
                    style: text.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Gap.sm),
        _MyDietMealsSection(onOpenDiet: onOpenDiet),
        // Protein left today, second from the end.
        if (isToday) ...[
          const SizedBox(height: Gap.sm),
          const ProteinToGoCard(),
        ],
        if (isToday && completeSummary.totalLoggedMeals > 0) ...[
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

/// "‹ Today ›" above the Daily log: step to earlier days to see or fix what
/// was logged, or open the list of past days.
class _DaySwitcher extends ConsumerWidget {
  const _DaySwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final viewed = ref.watch(foodLogDayProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = viewed ?? today;
    final notifier = ref.read(foodLogDayProvider.notifier);
    final label = viewed == null
        ? 'Today'
        : day == today.subtract(const Duration(days: 1))
        ? 'Yesterday'
        : DateFormat('EEE d MMM').format(day);
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous day',
          onPressed: () => notifier.show(day.subtract(const Duration(days: 1))),
          icon: const Icon(LucideIcons.chevronLeft),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: () => _showPastDays(context, ref),
            icon: const Icon(LucideIcons.calendarDays, size: 18),
            label: Text(
              label,
              style: text.titleMedium?.copyWith(color: colors.onSurface),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          onPressed: viewed == null
              ? null
              : () => notifier.show(day.add(const Duration(days: 1))),
          icon: const Icon(LucideIcons.chevronRight),
        ),
      ],
    );
  }
}

/// Every day with food logged, newest first, with its calories; tap one to
/// open it in the Daily log.
Future<void> _showPastDays(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final text = ctx.text;
      final fit = ctx.fit;
      final numFmt = NumberFormat.decimalPattern();
      final byDay = <String, List<FoodLogEntry>>{};
      for (final e in FitStorage.loadAllFoodLogs()) {
        byDay.putIfAbsent(FitStorage.dateKey(e.loggedAt), () => []).add(e);
      }
      final keys = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
      final target = ref.read(nutritionPlanProvider).targetCalories;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Food log history',
                        style: text.headlineSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: now,
                          firstDate: DateTime(now.year - 2),
                          lastDate: now,
                        );
                        if (picked == null) return;
                        ref.read(foodLogDayProvider.notifier).show(picked);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(LucideIcons.calendarSearch, size: 18),
                      label: const Text('Pick a date'),
                    ),
                  ],
                ),
              ),
              if (keys.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Gap.xl),
                  child: Text(
                    'No food logged yet. Days you log show up here.',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: keys.length,
                    itemBuilder: (_, i) {
                      final key = keys[i];
                      final entries = byDay[key]!;
                      final day = DateTime.parse(key);
                      final kcal = entries.fold<double>(
                        0,
                        (s, e) => s + e.calories,
                      );
                      final protein = entries.fold<double>(
                        0,
                        (s, e) => s + e.proteinG,
                      );
                      final over = kcal > target * 1.1;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: Gap.lg,
                        ),
                        title: Text(
                          DateFormat('EEEE d MMM yyyy').format(day),
                          style: text.titleSmall,
                        ),
                        subtitle: Text(
                          '${entries.length} '
                          '${entries.length == 1 ? 'food' : 'foods'} · '
                          'P ${protein.round()} g',
                          style: text.bodyMedium,
                        ),
                        trailing: Text(
                          '${numFmt.format(kcal.round())} kcal',
                          style: text.labelLarge?.copyWith(
                            color: over ? fit.warning : fit.accentText,
                          ),
                        ),
                        onTap: () {
                          ref.read(foodLogDayProvider.notifier).show(day);
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Meals the person saved in the meal builder: log again in one tap, edit
/// or delete.
///
/// Shows the newest one; the rest fold away behind the arrow.
class _MyDietMealsSection extends ConsumerStatefulWidget {
  const _MyDietMealsSection({required this.onOpenDiet});

  final VoidCallback onOpenDiet;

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

    final diet = ref.watch(dietPlanProvider);
    final dietTotals = ref.watch(dietTotalsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Your diet plan: create one, or log it, in the Your diet tab.
        Card(
          color: fit.accentText.withValues(alpha: 0.08),
          margin: const EdgeInsets.only(bottom: Gap.md),
          child: InkWell(
            borderRadius: Radii.cardBorder,
            onTap: widget.onOpenDiet,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.md,
                Gap.sm,
                Gap.sm,
                Gap.sm,
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.salad, color: fit.accentText),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          diet == null ? 'No diet plan yet' : 'Your diet plan',
                          style: text.titleSmall,
                        ),
                        Text(
                          diet == null
                              ? 'Build a day of meals for your goal'
                              : '${diet.meals.length} meals'
                                    '${dietTotals == null ? '' : ', ${numFmt.format(dietTotals.kcal.round())} kcal'}',
                          style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                  FilledButton.tonal(
                    onPressed: widget.onOpenDiet,
                    child: Text(
                      diet == null ? 'Create your diet' : 'Log your diet',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
                                fitSnackBar(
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
                                fitSnackBar(
                                  persist: false,
                                  duration: undoSnackBarDuration,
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
            fitSnackBar(
              persist: false,
              duration: undoSnackBarDuration,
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
        onTap: () => showEditFoodLogSheet(context, ref, entry),
        trailing: Icon(
          LucideIcons.pencil,
          size: 16,
          color: colors.onSurfaceVariant,
        ),
        title: Text(
          '${entry.foodName} (${FoodQuantity.trim(entry.servings)}x)',
          style: text.bodyLarge,
        ),
        subtitle: Text(
          '${entry.calories.round()} kcal · P ${entry.proteinG.round()} g, C ${entry.carbsG.round()} g, F ${entry.fatG.round()} g',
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
        final eats = ref.watch(userProfileProvider.select((p) => p.eats));
        bool fits(FoodItem f) => eats.allows(DietCompatibility.inferPattern(f));
        // Only foods that fit what the person eats (veg, egg, vegan).
        final matches = searchFoods(
          foods: allFoods,
          query: q,
          selectedCategory: selectedCategory,
          cuisinePreference: pref,
        ).where((m) => fits(m.food)).toList();
        // While typing, the Recent row stays, showing the recent and
        // frequent foods that match (same Manglish-aware search).
        final shortcuts = q.isEmpty
            ? (
                recent: recent,
                frequent: frequent,
                popular: popular.where(fits).toList(),
              )
            : (
                recent: recentMatching(q, recent, frequent, pref),
                frequent: const <FoodItem>[],
                popular: const <FoodItem>[],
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
            if (shortcuts.recent.isNotEmpty ||
                shortcuts.frequent.isNotEmpty ||
                shortcuts.popular.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.lg,
                    vertical: Gap.xxs,
                  ),
                  children: [
                    if (shortcuts.recent.isNotEmpty) ...[
                      Center(child: Text('Recent: ', style: text.labelSmall)),
                      ...shortcuts.recent.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ActionChip(
                            label: Text(f.name.split(',').first),
                            onPressed: () =>
                                showLogFoodSheet(context, ref, f, onLogged),
                          ),
                        ),
                      ),
                    ],
                    if (shortcuts.frequent.isNotEmpty) ...[
                      Center(child: Text('Frequent: ', style: text.labelSmall)),
                      ...shortcuts.frequent.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ActionChip(
                            label: Text(f.name.split(',').first),
                            onPressed: () =>
                                showLogFoodSheet(context, ref, f, onLogged),
                          ),
                        ),
                      ),
                    ],
                    if (shortcuts.popular.isNotEmpty) ...[
                      Center(child: Text('Popular: ', style: text.labelSmall)),
                      ...shortcuts.popular
                          .take(6)
                          .map(
                            (f) => Padding(
                              padding: const EdgeInsets.only(right: Gap.xs),
                              child: ActionChip(
                                label: Text(f.name.split('(').first.trim()),
                                onPressed: () =>
                                    showLogFoodSheet(context, ref, f, onLogged),
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
              ),
            if (eats != DietPattern.nonveg)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.sm, 0),
                child: Row(
                  children: [
                    Icon(foodTypeIcon(eats), size: 16, color: fit.accentText),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: Text(
                        'Showing ${eats.label.toLowerCase()} foods',
                        style: text.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final p = await showFoodTypeDialog(
                          context,
                          current: eats,
                        );
                        if (p == null) return;
                        await ref
                            .read(userProfileProvider.notifier)
                            .updateProfile(
                              ref
                                  .read(userProfileProvider)
                                  .copyWith(foodPattern: p),
                            );
                      },
                      child: const Text('Change'),
                    ),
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
                                      onTap: () => showLogFoodSheet(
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
    await showLogFoodSheet(context, ref, saved, onLogged);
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
      await showLogFoodSheet(context, ref, known, onLogged);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        fitSnackBar(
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
      fitSnackBar(content: Text(onlineStatusMessage(lookup.status))),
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
        // SafeArea keeps Save above the phone's navigation bar; the padding
        // keeps it above the keyboard.
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              Gap.lg,
              0,
              Gap.lg,
              MediaQuery.viewInsetsOf(sheetCtx).bottom + Gap.lg,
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
                    decoration: const InputDecoration(
                      labelText: 'Serving size',
                    ),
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

    // The preview uses the same rules as saving, so the Recomp goal (and
    // with it protein) follows the goal picked here.
    final draft = ProfileEdit.normalise(
      profile,
      profile.copyWith(
        goalType: _goal ?? profile.goalType,
        goalPace: GoalPace.fitFor(
          _goal ?? profile.goalType,
          _pace ?? profile.goalPace,
        ),
        activityLevel: _activity ?? profile.activityLevel,
      ),
    );
    final plan = HealthCalculators.buildNutritionPlan(draft);
    final changed =
        draft.goalType != profile.goalType ||
        draft.goalPace != profile.goalPace ||
        draft.activityLevel != profile.activityLevel;

    // One page: the answer at the top (it updates as you choose), then the
    // two choices that change it, then one button to use it.
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.md,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        Container(
          padding: Insets.card,
          decoration: BoxDecoration(
            gradient: fit.heroGradient,
            borderRadius: Radii.cardBorder,
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your daily target', style: text.titleSmall),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    numFmt.format(plan.targetCalories.round()),
                    style: text.displaySmall,
                  ),
                  const SizedBox(width: Gap.xxs),
                  Text('kcal a day', style: text.labelLarge),
                ],
              ),
              Text(
                'Maintenance ${numFmt.format(plan.tdee.round())} kcal. '
                'At rest ${numFmt.format(plan.bmr.round())} kcal.',
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: Gap.sm),
              Row(
                children: [
                  Expanded(
                    child: _CalcStat(
                      'Protein',
                      '${plan.proteinGrams.round()} g',
                      highlight: fit.protein,
                    ),
                  ),
                  Expanded(
                    child: _CalcStat(
                      'Carbs',
                      '${plan.carbsGrams.round()} g',
                      highlight: fit.carbs,
                    ),
                  ),
                  Expanded(
                    child: _CalcStat(
                      'Fat',
                      '${plan.fatGrams.round()} g',
                      highlight: fit.fat,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              Text(
                plan.proteinPlan.reason,
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              if (plan.under18GuardApplied)
                Text(
                  'Under 18: maintenance calories are used.',
                  style: text.bodySmall?.copyWith(color: fit.accentText),
                )
              else if (plan.deficitCapped)
                Text(
                  'Kept at a safe floor: never more than '
                  '${((1 - HealthCalculators.maxDeficitShare(draft.goalType)) * 100).round()}% '
                  'below maintenance.',
                  style: text.bodySmall?.copyWith(color: fit.accentText),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        Text('Goal', style: text.titleSmall),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            for (final g in GoalType.values)
              ChoiceChip(
                label: Text(g.short),
                selected: draft.goalType == g,
                onSelected: (_) => setState(() => _goal = g),
              ),
          ],
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          '${draft.goalType.label}: ${draft.goalType.subtitle.toLowerCase()}.',
          style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        if (draft.goalType != GoalType.maintain) ...[
          const SizedBox(height: Gap.md),
          Text('Pace', style: text.titleSmall),
          const SizedBox(height: Gap.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final p in GoalPace.optionsFor(draft.goalType))
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.xs),
                    child: ChoiceChip(
                      label: Text(p.labelFor(draft.goalType)),
                      selected: draft.goalPace == p,
                      onSelected: (_) => setState(() => _pace = p),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        Text('How active are you?', style: text.titleSmall),
        const SizedBox(height: Gap.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final level in ActivityLevel.values)
                Padding(
                  padding: const EdgeInsets.only(right: Gap.xs),
                  child: ChoiceChip(
                    label: Text(level.label),
                    selected: draft.activityLevel == level,
                    onSelected: (_) => setState(() => _activity = level),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          draft.activityLevel.description,
          style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.lg),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: !changed
              ? null
              : () async {
                  // Same rules as editing the profile: the goal weight points
                  // the right way, the Recomp goal follows, old tweaks reset.
                  await ref
                      .read(userProfileProvider.notifier)
                      .updateProfile(draft);
                  setState(() {
                    _goal = null;
                    _pace = null;
                    _activity = null;
                  });
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      fitSnackBar(
                        content: Text(
                          'Target saved: ${numFmt.format(plan.targetCalories.round())} kcal a day',
                        ),
                      ),
                    );
                  }
                },
          child: Text(
            changed ? 'Use this target' : 'This is your current target',
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Worked out from your age, height, weight and sex (Mifflin-St Jeor).',
          style: text.labelSmall?.copyWith(color: colors.onSurfaceVariant),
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
