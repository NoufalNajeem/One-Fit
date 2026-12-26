import '../../core/widgets/birth_date_field.dart';
import '../../core/widgets/name_field.dart';

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/goal_weight.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/profile_edit.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/value_adjuster.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Change name, body details, activity and goal after setup. Saving updates
/// every calculation in the app at once (calories, protein, water, diet).
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final UserProfile _original;
  late final TextEditingController _name;
  late UserProfile _draft;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _original = ref.read(userProfileProvider);
    _draft = _original;
    _name = TextEditingController(text: _original.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  UserProfile get _candidate => _draft.copyWith(name: _name.text);

  UnitSystem get _units => _draft.unitSystem;

  void _set(UserProfile next) => setState(() => _draft = next);

  /// After weight or height changes, keep the goal weight pointing the right
  /// way (a lose goal must stay below the current weight, and so on).
  void _setBody(UserProfile next) {
    if (next.goalType != GoalType.maintain) {
      final goal = next.goalWeightKg;
      final ok =
          goal != null &&
          GoalWeight.check(
            goal: next.goalType,
            currentKg: next.weightKg,
            goalKg: goal,
            heightCm: next.heightCm,
          ).isValid;
      if (!ok) {
        next = next.copyWith(
          goalWeightKg: GoalWeight.suggest(
            goal: next.goalType,
            weightKg: next.weightKg,
            heightCm: next.heightCm,
          ),
        );
      }
    }
    _set(next);
  }

  void _setGoal(GoalType goal) {
    if (goal == _draft.goalType) return;
    _set(
      _draft.copyWith(
        goalType: goal,
        goalPace: GoalPace.fitFor(goal, _draft.goalPace),
        goalWeightKg: GoalWeight.suggest(
          goal: goal,
          weightKg: _draft.weightKg,
          heightCm: _draft.heightCm,
        ),
        clearGoalWeight: goal == GoalType.maintain,
      ),
    );
  }

  Future<void> _save() async {
    final next = ProfileEdit.normalise(_original, _candidate);
    Haptics.light();
    setState(() => _saving = true);
    final profiles = ref.read(userProfileProvider.notifier);
    await profiles.updateProfile(next);
    if (next.weightKg != _original.weightKg) {
      // Keep the weight trend in step with the new weight.
      await ref
          .read(weightEntriesProvider.notifier)
          .logWeight(weightKg: next.weightKg);
    }
    if (!mounted) return;
    final plan = ref.read(nutritionPlanProvider);
    final messenger = ScaffoldMessenger.of(context);
    final kcal = NumberFormat.decimalPattern().format(
      plan.targetCalories.round(),
    );
    Navigator.of(context).pop();
    messenger.showSnackBar(
      fitSnackBar(content: Text('Saved. Your target is now $kcal kcal a day.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final candidate = _candidate;
    final problem = ProfileEdit.validate(candidate);
    final dirty = ProfileEdit.changed(_original, candidate);
    final canSave = dirty && problem == null && !_saving;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit your details')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Gap.lg),
              children: [
                _Preview(
                  before: HealthCalculators.buildNutritionPlan(_original),
                  after: HealthCalculators.buildNutritionPlan(
                    ProfileEdit.normalise(_original, candidate),
                  ),
                  under18: candidate.age < 18,
                ),
                const SizedBox(height: Gap.md),
                NameField(
                  controller: _name,
                  label: 'Name',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Gap.md),
                Text('Sex (for BMR calculation)', style: text.titleMedium),
                const SizedBox(height: Gap.xs),
                Wrap(
                  spacing: Gap.xs,
                  runSpacing: Gap.xs,
                  children: BiologicalSex.values
                      .map(
                        (s) => ChoiceChip(
                          label: Text(s.label),
                          selected: _draft.sex == s,
                          onSelected: (_) => _set(_draft.copyWith(sex: s)),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(child: Text('Units', style: text.titleMedium)),
                    SegmentedButton<UnitSystem>(
                      segments: const [
                        ButtonSegment(
                          value: UnitSystem.metric,
                          label: Text('Metric'),
                        ),
                        ButtonSegment(
                          value: UnitSystem.imperial,
                          label: Text('Imperial'),
                        ),
                      ],
                      selected: {_units},
                      onSelectionChanged: (s) =>
                          _set(_draft.copyWith(unitSystem: s.first)),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                _body(context),
                const SizedBox(height: Gap.md),
                _activity(context),
                const SizedBox(height: Gap.md),
                _goal(context),
                if (problem != null) ...[
                  const SizedBox(height: Gap.sm),
                  Text(
                    problem,
                    style: text.bodyMedium?.copyWith(
                      color: context.colors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xs,
                Gap.lg,
                Gap.md,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: canSave ? _save : null,
                  child: const Text('Save changes'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final nowYear = DateTime.now().year;
    final age = _draft.ageAtYear(nowYear);
    final metric = _units == UnitSystem.metric;
    double? parseNum(String t) =>
        double.tryParse(t.trim().replaceAll(',', '.'));

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BirthDateField(
              value: _draft.birthDate,
              ageText: (d) => '${_draft.copyWith(birthDate: d).age} yrs',
              onChanged: (d) => _set(_draft.copyWith(birthDate: d)),
            ),
            if (_draft.birthDate == null) ...[
              const SizedBox(height: Gap.xxs),
              Text(
                'Born in ${_draft.birthYear} ($age yrs). Add the full date '
                'for exact targets.',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: Gap.md),
            ValueAdjuster(
              label: 'Height',
              value: _draft.heightCm,
              min: HealthCalculators.minHeightCm,
              max: HealthCalculators.maxHeightCm,
              step: metric ? 1 : 2.54,
              valueText: UnitConverter.formatHeight(_draft.heightCm, _units),
              inputText: metric
                  ? _draft.heightCm.round().toString()
                  : (_draft.heightCm / 2.54).round().toString(),
              inputSuffix: metric ? 'cm' : 'in',
              decimalInput: false,
              parseInput: (t) {
                final n = parseNum(t);
                if (n == null) return null;
                return metric ? n : n * 2.54;
              },
              onChanged: (v) => _setBody(_draft.copyWith(heightCm: v)),
            ),
            const SizedBox(height: Gap.xs),
            ValueAdjuster(
              label: 'Weight',
              value: _draft.weightKg,
              min: HealthCalculators.minWeightKg,
              max: HealthCalculators.maxWeightKg,
              step: metric ? 0.5 : UnitConverter.lbToKg(1),
              valueText: UnitConverter.formatWeight(_draft.weightKg, _units),
              inputText: metric
                  ? _draft.weightKg.toStringAsFixed(1)
                  : UnitConverter.kgToLb(_draft.weightKg).toStringAsFixed(1),
              inputSuffix: metric ? 'kg' : 'lb',
              parseInput: (t) {
                final n = parseNum(t);
                if (n == null) return null;
                return metric ? n : UnitConverter.lbToKg(n);
              },
              onChanged: (v) => _setBody(_draft.copyWith(weightKg: v)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activity(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Activity level', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        ...ActivityLevel.values.map((level) {
          final selected = _draft.activityLevel == level;
          return Card(
            child: InkWell(
              borderRadius: Radii.cardBorder,
              onTap: () => _set(_draft.copyWith(activityLevel: level)),
              child: Padding(
                padding: Insets.card,
                child: Row(
                  children: [
                    Icon(
                      selected ? LucideIcons.circleCheck : LucideIcons.circle,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(level.label, style: text.titleMedium),
                          Text(level.description, style: text.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _goal(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final goalType = _draft.goalType;
    final goalKg = _draft.goalWeightKg;
    final metric = _units == UnitSystem.metric;

    Widget goalWeight() {
      final lose = goalType.losing;
      final low = lose
          ? math.max(
              HealthCalculators.minWeightKg,
              GoalWeight.minHealthyKg(_draft.heightCm) - 5,
            )
          : math.min(_draft.weightKg + 0.5, HealthCalculators.maxWeightKg);
      final high = lose
          ? math.max(low + 0.5, _draft.weightKg - 0.5)
          : HealthCalculators.maxWeightKg;
      final value = (goalKg ?? _draft.weightKg).clamp(low, high).toDouble();
      final check = GoalWeight.check(
        goal: goalType,
        currentKg: _draft.weightKg,
        goalKg: value,
        heightCm: _draft.heightCm,
      );
      final weeks = GoalWeight.weeksToGoal(
        goal: goalType,
        currentKg: _draft.weightKg,
        goalKg: value,
        pace: _draft.goalPace,
      );
      return Card(
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueAdjuster(
                label: 'Goal weight',
                value: value,
                min: low,
                max: high,
                step: metric ? 0.5 : UnitConverter.lbToKg(1),
                valueText: UnitConverter.formatWeight(value, _units),
                inputText: metric
                    ? value.toStringAsFixed(1)
                    : UnitConverter.kgToLb(value).toStringAsFixed(1),
                inputSuffix: metric ? 'kg' : 'lb',
                parseInput: (t) {
                  final n = double.tryParse(t.trim().replaceAll(',', '.'));
                  if (n == null) return null;
                  return metric ? n : UnitConverter.lbToKg(n);
                },
                onChanged: (v) => _set(_draft.copyWith(goalWeightKg: v)),
              ),
              if (check.error != null)
                Text(
                  check.error!,
                  style: text.bodyMedium?.copyWith(color: colors.error),
                )
              else ...[
                if (weeks != null)
                  Text(
                    'About $weeks weeks at this pace.',
                    style: text.bodyMedium,
                  ),
                if (check.warning != null)
                  Text(
                    check.warning!,
                    style: text.bodyMedium?.copyWith(color: fit.warning),
                  ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Goal', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: GoalType.values
              .map(
                (g) => ChoiceChip(
                  label: Text(g.short),
                  selected: goalType == g,
                  onSelected: (_) => _setGoal(g),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          '${goalType.label}: ${goalType.subtitle.toLowerCase()}.',
          style: text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (goalType != GoalType.maintain) ...[
          const SizedBox(height: Gap.sm),
          Text('Pace', style: text.titleMedium),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: GoalPace.optionsFor(goalType)
                .map(
                  (p) => ChoiceChip(
                    label: Text(p.labelFor(goalType)),
                    selected: _draft.goalPace == p,
                    onSelected: (_) => _set(_draft.copyWith(goalPace: p)),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: Gap.sm),
          goalWeight(),
        ],
      ],
    );
  }
}

/// Shows what the new details do to the daily targets before saving.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.before,
    required this.after,
    required this.under18,
  });

  final NutritionPlan before;
  final NutritionPlan after;
  final bool under18;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final fmt = NumberFormat.decimalPattern();
    final delta = (after.targetCalories - before.targetCalories).round();

    Widget stat(String label, String value, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelSmall),
          Text(value, style: text.titleMedium?.copyWith(color: color)),
        ],
      ),
    );

    return Container(
      padding: Insets.card,
      decoration: BoxDecoration(
        gradient: fit.heroGradient,
        borderRadius: Radii.heroBorder,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your daily targets', style: text.labelSmall),
          const SizedBox(height: Gap.xxs),
          Row(
            children: [
              stat(
                'Calories',
                '${fmt.format(after.targetCalories.round())} kcal',
                fit.calories,
              ),
              stat('Protein', '${after.proteinGrams.round()} g', fit.protein),
              stat('Water', '${fmt.format(after.waterGoalMl)} ml', fit.water),
            ],
          ),
          if (delta != 0)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text(
                '${delta > 0 ? '+' : ''}${fmt.format(delta)} kcal compared with now',
                style: text.bodyMedium?.copyWith(color: fit.accentText),
              ),
            ),
          if (under18)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text(
                'Maintenance targets are used automatically for users under 18.',
                style: text.bodyMedium?.copyWith(color: fit.accentText),
              ),
            ),
        ],
      ),
    );
  }
}
