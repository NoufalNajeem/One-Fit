import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/food_search.dart';
import '../../core/utils/food_quantity.dart';
import '../../core/utils/meal_builder.dart';
import '../../core/widgets/name_field.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Opens the meal builder. With [editing] it edits that saved diet meal;
/// otherwise it starts empty on [slot] (default: the meal for this hour).
/// [saveFirst] puts "Save as diet meal" first, for the My diet meals entry.
Future<void> showMealBuilderSheet(
  BuildContext context, {
  MealSlot? slot,
  SavedMealPlan? editing,
  bool saveFirst = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.94,
      child: MealBuilderSheet(
        slot: slot,
        editing: editing,
        saveFirst: saveFirst,
      ),
    ),
  );
}

/// Search the whole food list (English or Manglish), add several foods with
/// servings and oil, watch the meal's totals, then log it to today or save
/// it as a reusable diet meal.
class MealBuilderSheet extends ConsumerStatefulWidget {
  const MealBuilderSheet({
    super.key,
    this.slot,
    this.editing,
    this.saveFirst = false,
  });

  final MealSlot? slot;
  final SavedMealPlan? editing;
  final bool saveFirst;

  @override
  ConsumerState<MealBuilderSheet> createState() => _MealBuilderSheetState();
}

class _MealBuilderSheetState extends ConsumerState<MealBuilderSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.editing?.name ?? '',
  );
  late MealSlot _slot =
      widget.editing?.mealSlot ??
      widget.slot ??
      MealSlot.forHour(DateTime.now().hour);
  late final List<DietMealItem> _items = [...?widget.editing?.items];
  String _query = '';
  String _category = 'All';
  bool _showItems = true;

  bool get _isEditing => widget.editing != null;

  final _nameFocus = FocusNode();
  final _searchFocus = FocusNode();

  // Keeps the same search box when the fields above it hide for the
  // keyboard, so it keeps focus and the keyboard stays open.
  final _searchKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(_refresh);
    _searchFocus.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Map<String, FoodItem> get _foodsById => {
    for (final f in ref.read(allFoodsProvider).value ?? const <FoodItem>[])
      f.id: f,
  };

  void _add(FoodItem food) {
    setState(() {
      final i = _items.indexWhere((x) => x.foodId == food.id);
      if (i >= 0) {
        _items[i] = MealBuilder.update(
          _items[i],
          food,
          servings: _items[i].servings + 1,
        );
      } else {
        _items.add(MealBuilder.item(food));
      }
      _showItems = true;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        fitSnackBar(
          duration: const Duration(milliseconds: 1200),
          content: Text('Added ${food.name}'),
        ),
      );
  }

  void _setServings(int index, double servings) {
    final current = _items[index];
    final food = _foodsById[current.foodId];
    setState(() {
      _items[index] = food != null
          ? MealBuilder.update(current, food, servings: servings)
          : MealBuilder.rescale(current, servings);
    });
  }

  void _setOil(int index, OilLevel oil) {
    final food = _foodsById[_items[index].foodId];
    if (food == null) return;
    setState(
      () => _items[index] = MealBuilder.update(
        _items[index],
        food,
        oilLevel: oil,
      ),
    );
  }

  Future<void> _logToday() async {
    if (_items.isEmpty) return;
    final count = _items.length;
    await ref
        .read(foodLogProvider.notifier)
        .logMealItems(items: List.of(_items), mealSlot: _slot);
    if (!mounted) return;
    final name = _name.text.trim();
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      fitSnackBar(
        content: Text(
          'Logged ${name.isEmpty ? '$count ${count == 1 ? 'food' : 'foods'}' : name} to ${_slot.label.toLowerCase()}',
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_items.isEmpty) return;
    var name = _name.text.trim();
    if (name.isEmpty) {
      final typed = await showNameDialog(
        context,
        title: 'Name this diet meal',
        hint: 'e.g. Puttu kadala breakfast',
      );
      if (typed == null || typed.isEmpty || !mounted) return;
      name = typed;
      _name.text = typed;
    }
    final plan = SavedMealPlan(
      id: widget.editing?.id ?? 'meal_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      mealSlot: _slot,
      items: List.of(_items),
      createdAt: widget.editing?.createdAt ?? DateTime.now(),
    );
    await ref.read(dietPlansProvider.notifier).savePlan(plan);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      fitSnackBar(
        content: Text(
          _isEditing
              ? 'Saved changes to $name'
              : 'Saved $name to My diet meals',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final foods = ref.watch(allFoodsProvider).value ?? const <FoodItem>[];
    final pref = ref.watch(
      userProfileProvider.select((p) => p.cuisinePreference),
    );
    final categories = <String>{'All', ...foods.map((f) => f.category)};
    final matches = searchFoods(
      foods: foods,
      query: _query,
      selectedCategory: _category,
      cuisinePreference: pref,
    ).take(80).toList();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // With the keyboard up, show only what is being typed in: the name,
    // the search and its results, or a food's amount in the list below.
    final naming = keyboardOpen && _nameFocus.hasFocus;
    final searching = keyboardOpen && _searchFocus.hasFocus;
    final editingAmount = keyboardOpen && !naming && !searching;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEditing ? 'Edit diet meal' : 'Build a meal',
                  style: text.headlineMedium,
                ),
                if (!searching && !editingAmount) ...[
                  const SizedBox(height: Gap.sm),
                  NameField(
                    controller: _name,
                    focusNode: _nameFocus,
                    label: _isEditing
                        ? 'Meal name'
                        : 'Meal name (needed only to save)',
                    dialogTitle: 'Meal name',
                    hint: 'e.g. Puttu kadala breakfast',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: Gap.xs),
                  SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final s in MealSlot.values)
                          Padding(
                            padding: const EdgeInsets.only(right: Gap.xs),
                            child: ChoiceChip(
                              label: Text(s.label),
                              selected: _slot == s,
                              onSelected: (_) => setState(() => _slot = s),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (!naming && !editingAmount) ...[
                  const SizedBox(height: Gap.xs),
                  TextField(
                    key: _searchKey,
                    focusNode: _searchFocus,
                    onTapOutside: (_) => _searchFocus.unfocus(),
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Search foods or Manglish (putt, meen kari...)',
                      prefixIcon: Icon(LucideIcons.search),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: Gap.xs),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final c in categories)
                          Padding(
                            padding: const EdgeInsets.only(right: Gap.xs),
                            child: ChoiceChip(
                              label: Text(c),
                              selected: _category == c,
                              onSelected: (_) => setState(() => _category = c),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: foods.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : matches.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.xl),
                      child: Text(
                        'No food found. Try another spelling, or search '
                        'online from Food search.',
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
                      Gap.md,
                    ),
                    itemCount: matches.length,
                    itemBuilder: (_, i) => _ResultTile(
                      match: matches[i],
                      added: _items
                          .where((x) => x.foodId == matches[i].food.id)
                          .firstOrNull,
                      onAdd: () => _add(matches[i].food),
                    ),
                  ),
          ),
          _SummaryBar(
            items: _items,
            showItems: _showItems && !searching && !naming,
            onToggleItems: () => setState(() => _showItems = !_showItems),
            foodsById: _foodsById,
            onServings: _setServings,
            onOil: _setOil,
            onRemove: (i) => setState(() => _items.removeAt(i)),
            slot: _slot,
            isEditing: _isEditing,
            saveFirst: widget.saveFirst || _isEditing,
            onLog: _logToday,
            onSave: _save,
          ),
        ],
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.match,
    required this.added,
    required this.onAdd,
  });

  final FoodMatchResult match;
  final DietMealItem? added;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final food = match.food;
    final badges = <Widget>[
      if (food.approximate) _Badge('approx.', colors.onSurfaceVariant),
      if (food.proteinQuality == ProteinQuality.complete)
        _Badge('Complete protein', fit.accentText),
      if (food.proteinQuality == ProteinQuality.complementary)
        _Badge('Complementary', fit.steps),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.xs),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(food.name, style: text.titleMedium),
                  if (match.matchedAlias != null)
                    Text(
                      "matched '${match.matchedAlias}'",
                      style: text.labelSmall?.copyWith(color: fit.accentText),
                    ),
                  Text(
                    '${food.servingLabel} · ${food.calories.round()} kcal · '
                    'P ${food.proteinG.round()} · C ${food.carbsG.round()} · '
                    'F ${food.fatG.round()} g',
                    style: text.bodyMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: Gap.xxs),
                    Wrap(
                      spacing: Gap.xxs,
                      runSpacing: Gap.xxs,
                      children: badges,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Gap.xs),
            added == null
                ? FilledButton.tonalIcon(
                    onPressed: onAdd,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add'),
                  )
                : FilledButton.tonalIcon(
                    onPressed: onAdd,
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: Text(MealBuilder.servingsLabel(added!.servings)),
                  ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Gap.xs),
      ),
      child: Text(
        label,
        style: context.text.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

/// Running totals of the meal, the chosen foods (servings, oil, remove) and
/// the two actions.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.items,
    required this.showItems,
    required this.onToggleItems,
    required this.foodsById,
    required this.onServings,
    required this.onOil,
    required this.onRemove,
    required this.slot,
    required this.isEditing,
    required this.saveFirst,
    required this.onLog,
    required this.onSave,
  });

  final List<DietMealItem> items;
  final bool showItems;
  final VoidCallback onToggleItems;
  final Map<String, FoodItem> foodsById;
  final void Function(int, double) onServings;
  final void Function(int, OilLevel) onOil;
  final void Function(int) onRemove;
  final MealSlot slot;
  final bool isEditing;
  final bool saveFirst;
  final VoidCallback onLog;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final t = MealBuilder.totals(items);
    final tabular = const [FontFeature.tabularFigures()];
    final proteinNote = switch (t.proteinQuality) {
      null => null,
      ProteinQuality.complete => ('Complete protein', fit.steps),
      ProteinQuality.complementary => ('Complementary protein', fit.steps),
      ProteinQuality.incomplete => (
        'No complete protein yet: add egg, curd, fish or dal',
        fit.warning,
      ),
    };

    final log = FilledButton.icon(
      onPressed: items.isEmpty ? null : onLog,
      icon: const Icon(LucideIcons.utensils, size: 18),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('Log to ${slot.label.toLowerCase()}'),
      ),
    );
    final save = OutlinedButton.icon(
      onPressed: items.isEmpty ? null : onSave,
      icon: const Icon(LucideIcons.bookmarkPlus, size: 18),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(isEditing ? 'Save changes' : 'Save as diet meal'),
      ),
    );

    return Material(
      color: colors.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: items.isNotEmpty,
                label:
                    'Meal total ${t.calories.round()} kilocalories, protein ${t.proteinG.round()} grams, '
                    '${items.length} foods. ${showItems ? 'Hide' : 'Show'} foods',
                child: ExcludeSemantics(
                  child: InkWell(
                    onTap: items.isEmpty ? null : onToggleItems,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Text(
                            '${t.calories.round()}',
                            style: text.headlineSmall?.copyWith(
                              color: fit.calories,
                              fontFeatures: tabular,
                            ),
                          ),
                          Text(' kcal', style: text.labelLarge),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: Text(
                              'P ${t.proteinG.round()} · C ${t.carbsG.round()} · F ${t.fatG.round()} g',
                              style: text.bodyMedium?.copyWith(
                                fontFeatures: tabular,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${items.length} ${items.length == 1 ? 'food' : 'foods'}',
                            style: text.labelSmall,
                          ),
                          if (items.isNotEmpty)
                            Icon(
                              showItems
                                  ? LucideIcons.chevronDown
                                  : LucideIcons.chevronUp,
                              size: 18,
                              color: colors.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (proteinNote != null)
                Text(
                  proteinNote.$1,
                  style: text.labelSmall?.copyWith(color: proteinNote.$2),
                ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.xs),
                  child: Text(
                    'Tap Add on foods above to build your meal.',
                    style: text.bodyMedium,
                  ),
                ),
              if (showItems && items.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length,
                    itemBuilder: (_, i) => _ItemRow(
                      item: items[i],
                      supportsOil:
                          foodsById[items[i].foodId]?.supportsOilLevel ?? false,
                      onServings: (v) => onServings(i, v),
                      onOil: (o) => onOil(i, o),
                      onRemove: () => onRemove(i),
                    ),
                  ),
                ),
              const SizedBox(height: Gap.xs),
              Row(
                children: saveFirst
                    ? [
                        Expanded(child: save),
                        const SizedBox(width: Gap.xs),
                        Expanded(child: log),
                      ]
                    : [
                        Expanded(child: log),
                        const SizedBox(width: Gap.xs),
                        Expanded(child: save),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatefulWidget {
  const _ItemRow({
    required this.item,
    required this.supportsOil,
    required this.onServings,
    required this.onOil,
    required this.onRemove,
  });

  final DietMealItem item;
  final bool supportsOil;
  final ValueChanged<double> onServings;
  final ValueChanged<OilLevel> onOil;
  final VoidCallback onRemove;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

/// One chosen food: name, kcal, oil, and its amount, which can be typed
/// (0.25, 1/4, 1.5) or changed with − / +.
class _ItemRowState extends State<_ItemRow> {
  late final TextEditingController _ctrl = TextEditingController(
    text: _text(widget.item.servings),
  );
  final _focus = FocusNode();

  static String _text(double s) => FoodQuantity.trim(s);

  @override
  void didUpdateWidget(covariant _ItemRow old) {
    super.didUpdateWidget(old);
    // Follow − / + presses, but never rewrite what is being typed.
    if (!_focus.hasFocus &&
        FoodQuantity.parseAmount(_ctrl.text) != widget.item.servings) {
      _ctrl.text = _text(widget.item.servings);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final v = FoodQuantity.parseAmount(_ctrl.text);
    if (v == null) {
      _ctrl.text = _text(widget.item.servings);
    } else {
      widget.onServings(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final item = widget.item;
    final s = item.servings;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.foodName,
                  style: text.bodyLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${item.calories.round()} kcal · P ${item.proteinG.round()} g',
                  style: text.labelSmall,
                ),
                if (widget.supportsOil)
                  PopupMenuButton<OilLevel>(
                    tooltip: 'Cooking oil',
                    initialValue: item.oilLevel ?? OilLevel.normal,
                    onSelected: widget.onOil,
                    itemBuilder: (_) => [
                      for (final o in OilLevel.values)
                        PopupMenuItem(value: o, child: Text(o.label)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.droplet, size: 14),
                          const SizedBox(width: Gap.xxs),
                          Text(
                            'Oil: ${(item.oilLevel ?? OilLevel.normal).label}',
                            style: text.labelSmall,
                          ),
                          const Icon(LucideIcons.chevronDown, size: 14),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Less of ${item.foodName}',
            onPressed: s <= MealBuilder.minServings
                ? null
                : () => widget.onServings(s - MealBuilder.servingStep),
            icon: const Icon(LucideIcons.minus, size: 18),
          ),
          SizedBox(
            width: 64,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,/ ½¼¾]')),
              ],
              textInputAction: TextInputAction.done,
              style: text.titleSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                isDense: true,
                suffixText: 'x',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Gap.xs,
                  vertical: Gap.sm,
                ),
                semanticCounterText: 'Servings of ${item.foodName}',
              ),
              onSubmitted: (_) => _commit(),
              onTapOutside: (_) {
                if (_focus.hasFocus) {
                  _commit();
                  _focus.unfocus();
                }
              },
            ),
          ),
          IconButton(
            tooltip: 'More of ${item.foodName}',
            onPressed: s >= MealBuilder.maxServings
                ? null
                : () => widget.onServings(s + MealBuilder.servingStep),
            icon: const Icon(LucideIcons.plus, size: 18),
          ),
          IconButton(
            tooltip: 'Remove ${item.foodName}',
            onPressed: widget.onRemove,
            icon: const Icon(LucideIcons.x, size: 18),
          ),
        ],
      ),
    );
  }
}
