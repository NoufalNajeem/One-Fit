import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../core/models/diet_models.dart';
import '../../../core/models/fitness_models.dart';
import '../../../core/providers/diet_providers.dart';
import '../../../core/providers/fit_providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/diet_planner.dart';
import '../../../core/utils/goal_weight.dart';
import '../../../core/utils/health_calculators.dart';
import '../../../core/utils/recomp_calculator.dart';
import 'diet_texts.dart';

/// Asks a few questions, then builds the diet. Pops `true` once a plan is saved.
class DietWizardScreen extends ConsumerStatefulWidget {
  const DietWizardScreen({super.key, this.initial});

  /// Existing choices when editing a plan.
  final DietPreferences? initial;

  @override
  ConsumerState<DietWizardScreen> createState() => _DietWizardScreenState();
}

class _DietWizardScreenState extends ConsumerState<DietWizardScreen> {
  static const _steps = 6;
  int _step = 0;
  bool _building = false;

  late Set<HealthFlag> _flags;
  late bool _ack;
  late GoalType _goal;
  late GoalPace _pace;
  late int _meals;
  late DietPattern _pattern;
  late Set<DietAvoid> _avoid;
  late Set<String> _favs;
  final Set<DietRole> _expanded = {};

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final profile = ref.read(userProfileProvider);
    final advice = DietPlanner.adviceFor(profile);
    _flags = {...?init?.healthFlags};
    _ack = init?.acknowledgedDisclaimer ?? false;
    // Existing plan: keep the goal already in use. New plan: suggest one.
    final editing = init != null;
    _goal = editing ? profile.goalType : advice.goal;
    _pace = editing && DietPlanner.safePaces.contains(profile.goalPace)
        ? profile.goalPace
        : advice.pace;
    _meals = init?.mealsPerDay ?? 4;
    _pattern = init?.pattern ?? profile.eats;
    _avoid = {...?init?.avoid};
    _favs = {...?init?.favouriteIds};
  }

  UserProfile get _profile => ref.read(userProfileProvider);

  HealthGate get _gate => DietPlanner.gate(_flags, age: _profile.age);

  /// Pregnancy and under-18 stay on maintenance whatever is tapped.
  GoalType get _effectiveGoal =>
      _gate.level == GateLevel.restricted ? GoalType.maintain : _goal;

  DietPreferences get _prefs => DietPreferences(
    mealsPerDay: _meals,
    pattern: _pattern,
    avoid: _avoid,
    favouriteIds: _favs.toList(),
    healthFlags: _flags,
    acknowledgedDisclaimer: _ack,
  );

  UserProfile get _previewProfile => _profile.copyWith(
    goalType: _effectiveGoal,
    goalPace: _pace,
    calorieAdjustmentKcal: 0,
  );

  bool get _canContinue => switch (_step) {
    0 => _ack && !_gate.blocked,
    _ => true,
  };

  Future<void> _build() async {
    setState(() => _building = true);
    final notifier = ref.read(userProfileProvider.notifier);
    final profile = _profile;
    final goal = _effectiveGoal;

    final goalChanged =
        goal != profile.goalType ||
        (goal != GoalType.maintain && _pace != profile.goalPace);
    if (goalChanged) {
      final suggested = GoalWeight.suggest(
        goal: goal,
        weightKg: profile.weightKg,
        heightCm: profile.heightCm,
      );
      final keep =
          goal != GoalType.maintain &&
          profile.goalWeightKg != null &&
          GoalWeight.check(
            goal: goal,
            currentKg: profile.weightKg,
            goalKg: profile.goalWeightKg!,
            heightCm: profile.heightCm,
          ).isValid;
      await notifier.updateProfile(
        profile.copyWith(
          goalType: goal,
          goalPace: goal == GoalType.maintain ? profile.goalPace : _pace,
          calorieAdjustmentKcal: 0,
          clearBodyGoal: true,
          clearGoalWeight: goal == GoalType.maintain,
          goalWeightKg: keep ? null : suggested,
        ),
      );
    }
    await ref.read(dietPlanProvider.notifier).create(_prefs);
    if (mounted) Navigator.of(context).pop(true);
  }

  void _next() {
    if (_step == _steps - 1) {
      _build();
    } else {
      setState(() => _step++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final catalogAsync = ref.watch(dietCatalogProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null ? 'Create your diet' : 'Edit your diet',
        ),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xs),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: (_step + 1) / _steps,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(Gap.xxs),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Text('${_step + 1} of $_steps', style: text.labelSmall),
                ],
              ),
            ),
            Expanded(
              child: catalogAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) =>
                    const Center(child: Text('Could not load foods.')),
                data: (catalog) => ListView(
                  padding: const EdgeInsets.all(Gap.lg),
                  children: [_stepBody(context, catalog)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xs,
                Gap.lg,
                Gap.md,
              ),
              child: Row(
                children: [
                  if (_step > 0)
                    OutlinedButton(
                      onPressed: _building
                          ? null
                          : () => setState(() => _step--),
                      child: const Text('Back'),
                    ),
                  if (_step > 0) const SizedBox(width: Gap.sm),
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        onPressed: (_canContinue && !_building) ? _next : null,
                        child: _building
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Text(
                                _step == _steps - 1 ? 'Build my diet' : 'Next',
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepBody(BuildContext context, List<DietFood> catalog) =>
      switch (_step) {
        0 => _healthStep(context),
        1 => _goalStep(context),
        2 => _eatingStep(context),
        3 => _avoidStep(context),
        4 => _foodsStep(context, catalog),
        _ => _reviewStep(context),
      };

  // ------------------------------------------------------------- step 1

  Widget _heading(BuildContext context, String title, String subtitle) {
    final text = context.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.headlineMedium),
          const SizedBox(height: Gap.xxs),
          Text(subtitle, style: text.bodyMedium),
        ],
      ),
    );
  }

  Widget _noteCard(
    BuildContext context,
    IconData icon,
    String title,
    List<String> notes, {
    Color? tint,
  }) {
    final text = context.text;
    final colors = context.colors;
    return Card(
      color: tint?.withValues(alpha: 0.12) ?? colors.surfaceContainerHigh,
      child: Padding(
        padding: Insets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: tint ?? colors.onSurfaceVariant),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  for (final n in notes) ...[
                    const SizedBox(height: Gap.xxs),
                    Text(n, style: text.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _healthStep(BuildContext context) {
    final fit = context.fit;
    final gate = _gate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'Before we start',
          'A few quick questions so the plan is safe for you.',
        ),
        _noteCard(
          context,
          LucideIcons.heartPulse,
          DietTexts.disclaimerTitle,
          const [DietTexts.disclaimer],
        ),
        const SizedBox(height: Gap.md),
        Text('Do any of these apply to you?', style: context.text.titleMedium),
        for (final f in HealthFlag.values)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(f.label),
            value: _flags.contains(f),
            onChanged: (v) => setState(() {
              v == true ? _flags.add(f) : _flags.remove(f);
            }),
          ),
        if (gate.level != GateLevel.ok) ...[
          const SizedBox(height: Gap.xs),
          _noteCard(
            context,
            gate.blocked ? LucideIcons.heartPulse : LucideIcons.lightbulb,
            gate.title,
            gate.notes,
            tint: gate.blocked ? context.colors.error : fit.warning,
          ),
        ],
        const SizedBox(height: Gap.sm),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(DietTexts.acknowledge),
          value: _ack,
          onChanged: (v) => setState(() => _ack = v ?? false),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- step 2

  Widget _goalStep(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final profile = _profile;
    final advice = DietPlanner.adviceFor(profile);
    final bmi = RecompCalculator.bmi(profile.weightKg, profile.heightCm);
    final gate = _gate;
    final locked = gate.level == GateLevel.restricted;
    final goal = _effectiveGoal;
    final preview = HealthCalculators.buildNutritionPlan(_previewProfile);
    final nf = NumberFormat.decimalPattern();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'Your goal',
          'Built from the details in your profile.',
        ),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${profile.age} years, ${profile.heightCm.round()} cm, '
                  '${profile.weightKg.toStringAsFixed(1)} kg, BMI ${bmi.toStringAsFixed(1)}',
                  style: text.titleMedium,
                ),
                Text(profile.activityLevel.label, style: text.bodyMedium),
                const SizedBox(height: Gap.xs),
                Text(advice.reason, style: text.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        if (locked)
          _noteCard(
            context,
            LucideIcons.lightbulb,
            gate.title,
            gate.notes,
            tint: fit.warning,
          )
        else ...[
          Text('I want to', style: text.titleMedium),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (final g in GoalType.values)
                ChoiceChip(
                  label: Text(g.short),
                  selected: goal == g,
                  onSelected: (_) => setState(() => _goal = g),
                ),
            ],
          ),
        ],
        if (goal != GoalType.maintain) ...[
          const SizedBox(height: Gap.md),
          Text('How fast?', style: text.titleMedium),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (final p in DietPlanner.safePaces.where(
                GoalPace.optionsFor(goal).contains,
              ))
                ChoiceChip(
                  label: Text(
                    '${DietPlanner.paceLabel(p)}'
                    '${(goal == advice.goal && p == advice.pace) ? '  (recommended)' : ''}',
                  ),
                  selected: _pace == p,
                  onSelected: (_) => setState(() => _pace = p),
                ),
            ],
          ),
          const SizedBox(height: Gap.xs),
          Text(DietTexts.paceNote, style: text.labelSmall),
        ],
        const SizedBox(height: Gap.md),
        Card(
          color: context.colors.surfaceContainerHigh,
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your daily targets', style: text.titleMedium),
                const SizedBox(height: Gap.xxs),
                Text(
                  '${nf.format(preview.targetCalories.round())} kcal',
                  style: text.displaySmall,
                ),
                Text(
                  'Protein ${preview.proteinGrams.round()} g, carbs '
                  '${preview.carbsGrams.round()} g, fat ${preview.fatGrams.round()} g, '
                  'fibre ${DietPlanner.fiberTarget(preview.targetCalories).round()} g or more',
                  style: text.bodyMedium,
                ),
                if (preview.deficitCapped)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.xxs),
                    child: Text(
                      'Held at a safe minimum.',
                      style: text.labelLarge?.copyWith(color: fit.warning),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- step 3

  Widget _eatingStep(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'How you eat',
          'This shapes which foods go in your plan.',
        ),
        Text('Meals a day', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          children: [
            for (final n in [3, 4, 5, 6])
              ChoiceChip(
                label: Text('$n meals'),
                selected: _meals == n,
                onSelected: (_) => setState(() => _meals = n),
              ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        Text(DietTexts.mealsNote, style: text.labelSmall),
        const SizedBox(height: Gap.md),
        Text('Eating style', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        for (final p in DietPattern.values)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: Radii.cardBorder,
                side: BorderSide(
                  color: _pattern == p ? colors.primary : colors.outlineVariant,
                  width: _pattern == p ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _pattern = p),
                child: Padding(
                  padding: Insets.card,
                  child: Row(
                    children: [
                      Icon(
                        _pattern == p
                            ? LucideIcons.circleCheck
                            : LucideIcons.circle,
                        color: _pattern == p
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.label, style: text.titleMedium),
                            Text(p.subtitle, style: text.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------- step 4

  Widget _avoidStep(BuildContext context) {
    final text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'Anything to avoid?',
          'Allergies, dislikes or beliefs. These foods will never appear in your plan.',
        ),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            for (final a in DietAvoid.values)
              FilterChip(
                label: Text(a.label),
                selected: _avoid.contains(a),
                onSelected: (v) => setState(() {
                  v ? _avoid.add(a) : _avoid.remove(a);
                }),
              ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Text(
          _avoid.isEmpty
              ? 'Leave this empty if you eat everything in your eating style.'
              : '${_avoid.length} selected. Tap again to remove.',
          style: text.labelSmall,
        ),
      ],
    );
  }

  // ------------------------------------------------------------- step 5

  static const _groups = <(String, Set<DietRole>)>[
    ('Protein', {DietRole.protein}),
    ('Carbs and grains', {DietRole.carb}),
    ('Vegetables', {DietRole.veg}),
    ('Fruits', {DietRole.fruit}),
    ('Dairy, nuts and snacks', {DietRole.dairy, DietRole.fat, DietRole.snack}),
  ];

  Widget _foodsStep(BuildContext context, List<DietFood> catalog) {
    final text = context.text;
    final prefs = _prefs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'Foods you like',
          'Optional. Pick what you enjoy and your plan will use these first. Skip to let us choose.',
        ),
        for (final (title, roles) in _groups) ...[
          Builder(
            builder: (context) {
              final all =
                  DietPlanner.options(
                    catalog: catalog,
                    prefs: prefs,
                    roles: roles,
                    includeLimited: false,
                  )..sort((a, b) {
                    final ka =
                        (a.food.cuisine == 'kerala' ||
                            a.food.category == 'Kerala')
                        ? 0
                        : 1;
                    final kb =
                        (b.food.cuisine == 'kerala' ||
                            b.food.category == 'Kerala')
                        ? 0
                        : 1;
                    return ka != kb
                        ? ka.compareTo(kb)
                        : a.food.name.compareTo(b.food.name);
                  });
              final key = roles.first;
              final open = _expanded.contains(key);
              final shown = open ? all : all.take(10).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.xs),
                    child: Text(title, style: text.titleMedium),
                  ),
                  Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: [
                      for (final f in shown)
                        FilterChip(
                          label: Text(
                            f.food.name.split(RegExp(r'\s*[\(,]')).first,
                          ),
                          selected: _favs.contains(f.id),
                          onSelected: (v) => setState(() {
                            v ? _favs.add(f.id) : _favs.remove(f.id);
                          }),
                        ),
                    ],
                  ),
                  if (all.length > 10)
                    TextButton(
                      onPressed: () => setState(() {
                        open ? _expanded.remove(key) : _expanded.add(key);
                      }),
                      child: Text(
                        open ? 'Show fewer' : 'Show all ${all.length}',
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: Gap.xs),
        Text('${_favs.length} picked', style: text.labelSmall),
      ],
    );
  }

  // ------------------------------------------------------------- step 6

  Widget _reviewStep(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final gate = _gate;
    final preview = HealthCalculators.buildNutritionPlan(_previewProfile);
    final goal = _effectiveGoal;
    final nf = NumberFormat.decimalPattern();

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(label, style: text.labelLarge)),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          context,
          'Ready to build',
          'Check your choices, then build your diet.',
        ),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row('Goal', switch (goal) {
                  GoalType.maintain => 'Maintain weight',
                  GoalType.lose => 'Lose ${DietPlanner.paceLabel(_pace)}',
                  GoalType.fatLoss =>
                    'Lose fat, ${DietPlanner.paceLabel(_pace)}',
                  GoalType.gain =>
                    'Gain muscle, ${DietPlanner.paceLabel(_pace)}',
                  GoalType.weightGain =>
                    'Gain weight, ${DietPlanner.paceLabel(_pace, goal: goal)}',
                }),
                row(
                  'Calories',
                  '${nf.format(preview.targetCalories.round())} kcal a day',
                ),
                row('Protein', '${preview.proteinGrams.round()} g a day'),
                row('Meals', '$_meals a day'),
                row('Eating style', _pattern.label),
                row(
                  'Avoiding',
                  _avoid.isEmpty
                      ? 'Nothing'
                      : _avoid.map((a) => a.label).join(', '),
                ),
                row(
                  'Liked foods',
                  _favs.isEmpty ? 'We will choose' : '${_favs.length} picked',
                ),
              ],
            ),
          ),
        ),
        if (gate.level == GateLevel.caution) ...[
          const SizedBox(height: Gap.sm),
          _noteCard(
            context,
            LucideIcons.lightbulb,
            gate.title,
            gate.notes,
            tint: fit.warning,
          ),
        ],
        const SizedBox(height: Gap.sm),
        _noteCard(
          context,
          LucideIcons.heartPulse,
          DietTexts.disclaimerTitle,
          const [
            'Based on standard guidelines. If you have a medical condition, check with your doctor first.',
          ],
        ),
      ],
    );
  }
}
