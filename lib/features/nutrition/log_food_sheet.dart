import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/food_quantity.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// The amount, meal, day and oil sheet for logging one food. Used by Food
/// search, Recent foods and, with [editing], to change or delete a food
/// already logged.
///
/// [day] is the day to log to (date only); null means the day shown in the
/// Daily log, which is today unless the person moved to another day.
Future<void> showLogFoodSheet(
  BuildContext context,
  WidgetRef ref,
  FoodItem food,
  VoidCallback onLogged, {
  FoodLogEntry? editing,
  DateTime? day,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => LogFoodSheet(
      food: food,
      editing: editing,
      day: day ?? ref.read(foodLogDayProvider),
    ),
  );
  if (result == null) return;
  onLogged();
  messenger
    ?..clearSnackBars()
    ..showSnackBar(fitSnackBar(content: Text(result)));
}

/// Opens the edit sheet for a food already logged.
Future<void> showEditFoodLogSheet(
  BuildContext context,
  WidgetRef ref,
  FoodLogEntry entry,
) async {
  final foods = ref.read(allFoodsProvider).value ?? const <FoodItem>[];
  final food =
      foods.where((f) => f.id == entry.foodId).firstOrNull ??
      foodFromEntry(entry);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final notifier = ref.read(foodLogProvider.notifier);
  final result = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => LogFoodSheet(food: food, editing: entry),
  );
  if (result == null) return;
  if (result == LogFoodSheet.deleted) {
    messenger
      ?..clearSnackBars()
      ..showSnackBar(
        fitSnackBar(
          persist: false,
          duration: undoSnackBarDuration,
          content: Text('Removed ${entry.foodName}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => notifier.restoreEntry(entry),
          ),
        ),
      );
    return;
  }
  messenger
    ?..clearSnackBars()
    ..showSnackBar(fitSnackBar(content: Text(result)));
}

/// A food rebuilt from a log entry, for foods no longer in the list (an
/// online result or a deleted custom food). One serving = what was logged
/// for one serving.
FoodItem foodFromEntry(FoodLogEntry e) {
  final s = e.servings <= 0 ? 1.0 : e.servings;
  return FoodItem(
    id: e.foodId,
    name: e.foodName,
    category: 'Logged',
    servingLabel: e.servingLabel,
    servingGrams: 0,
    calories: e.calories / s,
    proteinG: e.proteinG / s,
    carbsG: e.carbsG / s,
    fatG: e.fatG / s,
    note: '',
    proteinQuality: e.proteinQuality,
  );
}

class LogFoodSheet extends ConsumerStatefulWidget {
  const LogFoodSheet({super.key, required this.food, this.editing, this.day});

  /// Returned when the person deleted the entry.
  static const deleted = '__deleted__';

  final FoodItem food;
  final FoodLogEntry? editing;
  final DateTime? day;

  @override
  ConsumerState<LogFoodSheet> createState() => _LogFoodSheetState();
}

class _LogFoodSheetState extends ConsumerState<LogFoodSheet> {
  late MealSlot _slot;
  late double _servings;
  late OilLevel _oil;
  late DateTime _day;
  late final FoodUnit? _unit = FoodQuantity.parseUnit(widget.food.servingLabel);
  late final TextEditingController _amount;
  late final TextEditingController _grams;
  final _amountFocus = FocusNode();

  FoodItem get food => widget.food;
  bool get _weighable => food.servingGrams > 0;
  bool get _isEditing => widget.editing != null;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final now = DateTime.now();
    _slot = e?.mealSlot ?? MealSlot.forHour(now.hour);
    _servings = e?.servings ?? 1.0;
    _oil = e?.oilLevel ?? OilLevel.normal;
    _day = _dateOnly(e?.loggedAt ?? widget.day ?? now);
    _amount = TextEditingController(text: _amountText());
    _grams = TextEditingController(
      text: _weighable ? FoodQuantity.trim(_servings * food.servingGrams) : '',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _grams.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  /// The amount in the food's own unit ("2" eggs) or in servings.
  double get _shownAmount =>
      _unit != null ? _servings * _unit.perServing : _servings;

  String _amountText() => FoodQuantity.trim(_shownAmount);

  /// Sets servings from a button or chip and updates both fields.
  void _setServings(double v) {
    setState(() {
      _servings = v.clamp(0.05, 50.0).toDouble();
      _amount.text = _amountText();
      if (_weighable) {
        _grams.text = FoodQuantity.trim(_servings * food.servingGrams);
      }
    });
  }

  double get _step => _unit != null ? _unit.step / _unit.perServing : 0.25;

  bool get _isToday => _day == _dateOnly(DateTime.now());

  /// That day's intake after this food, compared with the plan.
  IntakeCheck _intakeAfter(OilAdjustedMacros adding) {
    final key = FitStorage.dateKey(_day);
    final logs = ref
        .read(dayFoodLogProvider(key))
        .where((e) => e.id != widget.editing?.id)
        .toList();
    final t = totalsOf(logs);
    return HealthCalculators.checkIntake(
      kcal: t.calories + adding.calories,
      proteinG: t.proteinG + adding.proteinG,
      carbsG: t.carbsG + adding.carbsG,
      fatG: t.fatG + adding.fatG,
      plan: ref.read(nutritionPlanProvider),
    );
  }

  String _dayLabel(DateTime d) {
    final today = _dateOnly(DateTime.now());
    if (d == today) return 'Today';
    if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('EEE d MMM').format(d);
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: now,
      helpText: 'Which day did you eat it?',
    );
    if (picked != null) setState(() => _day = _dateOnly(picked));
  }

  /// The time the log is saved at: an edited entry keeps its time unless
  /// its day or meal changed; else [MealSlot.logTime].
  DateTime _savedAt(DateTime now) {
    final e = widget.editing;
    if (e != null && _dateOnly(e.loggedAt) == _day && e.mealSlot == _slot) {
      return e.loggedAt;
    }
    return MealSlot.logTime(_slot, _day, now);
  }

  Future<void> _save(OilAdjustedMacros adjusted) async {
    Haptics.light();
    final overMessage = _intakeAfter(adjusted).message;
    final now = DateTime.now();
    final notifier = ref.read(foodLogProvider.notifier);
    final e = widget.editing;
    final oil = food.supportsOilLevel ? _oil : null;
    if (e != null) {
      await notifier.updateEntry(
        e.copyWith(
          mealSlot: _slot,
          servings: _servings,
          calories: adjusted.calories,
          proteinG: adjusted.proteinG,
          carbsG: adjusted.carbsG,
          fatG: adjusted.fatG,
          oilLevel: oil,
          servingLabel: oil != null
              ? '${food.servingLabel} (${oil.label})'
              : food.servingLabel,
          loggedAt: _savedAt(now),
        ),
      );
    } else {
      await notifier.logFood(
        food: food,
        mealSlot: _slot,
        servings: _servings,
        oilLevel: oil,
        timestamp: MealSlot.logTime(_slot, _day, now),
      );
    }
    if (!mounted) return;
    final where = _isToday ? '' : ' to ${_dayLabel(_day).toLowerCase()}';
    final base = e != null ? 'Saved changes$where' : 'Food logged$where';
    Navigator.pop(
      context,
      overMessage == null ? base : '$base. You are $overMessage.',
    );
  }

  Future<void> _delete() async {
    final e = widget.editing;
    if (e == null) return;
    await ref.read(foodLogProvider.notifier).removeFood(e.id);
    if (mounted) Navigator.pop(context, LogFoodSheet.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final unit = _unit;
    final adjusted = HealthCalculators.applyOilLevel(
      food,
      food.supportsOilLevel ? _oil : null,
      servings: _servings,
    );
    final check = _intakeAfter(adjusted);
    final today = _dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final otherDay = _day != today && _day != yesterday;
    final unitName = unit != null
        ? unit.unit
        : (_servings == 1 ? 'serving' : 'servings');

    // One line of chips that swipes sideways instead of wrapping.
    Widget chipLine(List<Widget> chips) => SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );

    return SafeArea(
      child: Padding(
        // Room for the keyboard so the amount fields stay visible.
        padding: EdgeInsets.fromLTRB(
          Gap.lg,
          0,
          Gap.lg,
          Gap.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(food.name, style: text.headlineMedium),
              const SizedBox(height: Gap.xxs),
              Text(
                '${FoodQuantity.trim(_shownAmount)} $unitName: '
                '${adjusted.calories.round()} kcal (P ${adjusted.proteinG.round()}g, '
                'C ${adjusted.carbsG.round()}g, F ${adjusted.fatG.round()}g)',
                style: text.titleMedium?.copyWith(color: fit.accentText),
              ),
              if (food.note.isNotEmpty) ...[
                const SizedBox(height: Gap.xs),
                Text(food.note, style: text.bodyMedium),
              ],
              if (check.message != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.sm),
                  child: Container(
                    width: double.infinity,
                    padding: Insets.card,
                    decoration: BoxDecoration(
                      color: fit.warning.withValues(alpha: 0.12),
                      borderRadius: Radii.inputBorder,
                    ),
                    child: Text(
                      'This puts you ${check.message}. You can still log it.',
                      style: text.bodyMedium,
                    ),
                  ),
                ),
              const SizedBox(height: Gap.md),
              Text('Day', style: text.titleMedium),
              const SizedBox(height: Gap.xxs),
              chipLine([
                ChoiceChip(
                  label: const Text('Today'),
                  selected: _day == today,
                  onSelected: (_) => setState(() => _day = today),
                ),
                ChoiceChip(
                  label: const Text('Yesterday'),
                  selected: _day == yesterday,
                  onSelected: (_) => setState(() => _day = yesterday),
                ),
                ChoiceChip(
                  avatar: Icon(
                    LucideIcons.calendarDays,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  label: Text(otherDay ? _dayLabel(_day) : 'Other day'),
                  selected: otherDay,
                  showCheckmark: false,
                  onSelected: (_) => _pickDay(),
                ),
              ]),
              const SizedBox(height: Gap.sm),
              Text('Meal', style: text.titleMedium),
              const SizedBox(height: Gap.xxs),
              chipLine([
                for (final m in MealSlot.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _slot == m,
                    onSelected: (_) => setState(() => _slot = m),
                  ),
              ]),
              // When the meal is, and the time it is saved at.
              Text(
                '${_slot.label}: ${_slot.window}. Saved at '
                '${DateFormat.jm().format(_savedAt(DateTime.now()))}.',
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              if (food.supportsOilLevel) ...[
                const SizedBox(height: Gap.sm),
                Text('Cooking oil level', style: text.titleMedium),
                const SizedBox(height: Gap.xxs),
                Text(
                  'Adjusts ~40 kcal per tsp of coconut oil',
                  style: text.bodyMedium,
                ),
                chipLine([
                  for (final o in OilLevel.values)
                    ChoiceChip(
                      label: Text(o.label),
                      selected: _oil == o,
                      onSelected: (_) => setState(() => _oil = o),
                    ),
                ]),
              ],
              const SizedBox(height: Gap.md),
              Text('How much?', style: text.titleMedium),
              const SizedBox(height: Gap.xxs),
              Text(
                '1 serving = ${food.servingLabel}. Type any amount, '
                'like 0.25 or 1/4.',
                style: text.labelSmall,
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  IconButton.filledTonal(
                    iconSize: 24,
                    tooltip: unit != null
                        ? 'Fewer ${unit.unit}'
                        : 'Fewer servings',
                    onPressed: _servings <= 0.05
                        ? null
                        : () => _setServings(
                            _servings - _step < 0.05 ? 0.05 : _servings - _step,
                          ),
                    icon: const Icon(LucideIcons.minus),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('log-amount'),
                      controller: _amount,
                      focusNode: _amountFocus,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.,/ ½¼¾]'),
                        ),
                      ],
                      textInputAction: TextInputAction.done,
                      onTapOutside: (_) => _amountFocus.unfocus(),
                      decoration: InputDecoration(
                        labelText: unit != null
                            ? 'Amount (${unit.unit})'
                            : 'Servings',
                      ),
                      onChanged: (t) {
                        final v = FoodQuantity.parseAmount(t);
                        if (v == null) return;
                        setState(() {
                          _servings = (unit != null ? v / unit.perServing : v)
                              .clamp(0.05, 50.0)
                              .toDouble();
                          if (_weighable) {
                            _grams.text = FoodQuantity.trim(
                              _servings * food.servingGrams,
                            );
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  IconButton.filledTonal(
                    iconSize: 24,
                    tooltip: unit != null
                        ? 'More ${unit.unit}'
                        : 'More servings',
                    onPressed: _servings >= 50
                        ? null
                        : () => _setServings(_servings + _step),
                    icon: const Icon(LucideIcons.plus),
                  ),
                ],
              ),
              if (unit != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.xxs),
                  child: Center(
                    child: Text(
                      '= ${FoodQuantity.trim(_servings)} '
                      '${_servings == 1 ? 'serving' : 'servings'}',
                      style: text.labelSmall,
                    ),
                  ),
                ),
              const SizedBox(height: Gap.sm),
              Text('Servings', style: text.labelSmall),
              chipLine([
                for (final q in const [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0])
                  ChoiceChip(
                    label: Text(switch (q) {
                      0.25 => '1/4',
                      0.5 => '1/2',
                      0.75 => '3/4',
                      _ => FoodQuantity.trim(q),
                    }),
                    selected: (_servings - q).abs() < 0.001,
                    onSelected: (_) => _setServings(q),
                  ),
              ]),
              if (_weighable) ...[
                const SizedBox(height: Gap.sm),
                TextField(
                  controller: _grams,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  decoration: const InputDecoration(
                    labelText: 'Or type the weight',
                    suffixText: 'g',
                  ),
                  onChanged: (t) {
                    final g = double.tryParse(t.trim().replaceAll(',', '.'));
                    final next = g == null
                        ? null
                        : FoodQuantity.servingsForGrams(g, food.servingGrams);
                    if (next != null) {
                      setState(() {
                        _servings = next;
                        _amount.text = _amountText();
                      });
                    }
                  },
                ),
              ],
              const SizedBox(height: Gap.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _save(adjusted),
                  child: Text(
                    _isEditing
                        ? 'Save changes'
                        : (_isToday
                              ? 'Log food'
                              : 'Log to ${_dayLabel(_day).toLowerCase()}'),
                  ),
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: Gap.xs),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.error,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _delete,
                    icon: const Icon(LucideIcons.trash2, size: 18),
                    label: const Text('Delete from log'),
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
