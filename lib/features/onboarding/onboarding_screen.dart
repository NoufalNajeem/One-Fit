import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/birth_date_field.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sensor_health_service.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/goal_weight.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/value_adjuster.dart';

/// 6-step onboarding flow following `fit-one-fitness-ux` §1.
/// Skippable starting from step 3; sensible defaults pre-filled throughout.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  late final TextEditingController _nameController;

  int _step = 0;
  late int _birthYear;
  DateTime? _birthDate;

  BiologicalSex _sex = BiologicalSex.preferNotToSay;
  double _heightCm = 172;
  double _weightKg = 70;
  UnitSystem _units = UnitSystem.metric;
  GoalType _goalType = GoalType.maintain;
  GoalPace _goalPace = GoalPace.moderate;
  double? _goalWeightKg;
  ActivityLevel _activityLevel = ActivityLevel.moderate;
  CuisinePreference _cuisinePreference = CuisinePreference.kerala;

  bool _activityGranted = false;
  bool _notificationsGranted = false;
  bool _healthGranted = false;

  static const int _totalSteps = 6;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(userProfileProvider);
    _nameController = TextEditingController(
      text: initial.name == 'Athlete' ? '' : initial.name,
    );
    _birthYear = initial.birthYear;
    _birthDate = initial.birthDate;

    _sex = initial.sex;
    _heightCm = initial.heightCm;
    _weightKg = initial.weightKg;
    _units = initial.unitSystem;
    _goalType = initial.goalType;
    _goalPace = initial.goalPace;
    _goalWeightKg = initial.goalWeightKg;
    _activityLevel = initial.activityLevel;
    _cuisinePreference = initial.cuisinePreference;
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  UserProfile get _draftProfile => UserProfile(
    name: _nameController.text.trim().isEmpty
        ? 'Athlete'
        : _nameController.text.trim(),
    birthYear: _birthDate?.year ?? _birthYear,
    birthDate: _birthDate,
    sex: _sex,
    heightCm: _heightCm,
    weightKg: _weightKg,
    activityLevel: _activityLevel,
    goalType: _goalType,
    goalPace: _goalPace,
    goalWeightKg: _effectiveGoalWeight,
    unitSystem: _units,
    cuisinePreference: _cuisinePreference,
    healthSyncEnabled: _healthGranted,
    waterRemindersEnabled: true,
    idleAlertsEnabled: true,
    onboardingComplete: true,
  );

  void _goToStep(int target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(target);
    } else {
      _pageController.animateToPage(
        target,
        duration: Motion.medium,
        curve: Motion.emphasizedDecelerate,
      );
    }
  }

  void _next() {
    if (_step < _totalSteps - 1) {
      _goToStep(_step + 1);
    } else {
      _complete();
    }
  }

  void _back() {
    if (_step > 0) _goToStep(_step - 1);
  }

  Future<void> _complete() async {
    final profile = _draftProfile;
    // Women get cycle tracking on from the start (the Cycle tab shows);
    // it can be turned off in Settings.
    if (profile.sex == BiologicalSex.female) {
      await ref.read(cycleProvider.notifier).setEnabled(true);
    }
    await ref.read(userProfileProvider.notifier).completeOnboarding(profile);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fit = context.fit;
    final text = context.text;
    final plan = HealthCalculators.buildNutritionPlan(_draftProfile);
    final numFmt = NumberFormat.decimalPattern();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.maxContentWidth,
            ),
            child: Column(
              children: [
                // The welcome page is full screen; setup steps get the header.
                if (_step > 0) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.lg,
                      Gap.md,
                      Gap.lg,
                      Gap.xs,
                    ),
                    child: Row(
                      children: [
                        if (_step > 0)
                          IconButton(
                            tooltip: 'Previous step',
                            onPressed: _back,
                            icon: const Icon(LucideIcons.arrowLeft),
                          )
                        else
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.flame,
                              color: fit.accentText,
                              size: 22,
                            ),
                          ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Fit One', style: text.titleMedium),
                              Text(
                                'Step $_step of ${_totalSteps - 1}',
                                style: text.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        if (_step >= 2)
                          TextButton(
                            onPressed: _complete,
                            child: const Text('Skip'),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: Insets.screen,
                    child: Row(
                      children: List.generate(_totalSteps - 1, (i) {
                        final active = i < _step;
                        return Expanded(
                          child: Container(
                            height: 4,
                            margin: EdgeInsets.only(
                              right: i == _totalSteps - 2 ? 0 : Gap.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? colors.primary
                                  : colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(Gap.xxs),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
                Expanded(
                  // Keyed so the pages keep their place when the header
                  // above appears after the welcome page.
                  key: const ValueKey('onboarding-pages'),
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (idx) => setState(() => _step = idx),
                    children: [
                      _buildWelcomeStep(context),
                      _buildAboutYouStep(context),
                      _buildGoalStep(context, plan, numFmt),
                      _buildActivityStep(context),
                      _buildPermissionsStep(context),
                      _buildSummaryStep(context, plan, numFmt),
                    ],
                  ),
                ),
                if (_step > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.lg,
                      Gap.xs,
                      Gap.lg,
                      Gap.lg,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed:
                            (_step == 1 && _birthDate == null) ||
                                (_step == 2 && !_goalCheck.isValid)
                            ? null
                            : _next,
                        child: Text(
                          _step == _totalSteps - 1 ? 'Start' : 'Next',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// First thing a new user sees: the brand, what the app does, one button.
  Widget _buildWelcomeStep(BuildContext context) {
    final colors = context.colors;
    final fit = context.fit;
    final text = context.text;
    final still = MediaQuery.disableAnimationsOf(context);

    Widget feature(IconData icon, Color color, String title, String body) =>
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: Radii.inputBorder,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleMedium),
                    Text(
                      body,
                      style: text.bodyMedium?.copyWith(color: colors.onSurface),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Gap.xl),
        Semantics(
          image: true,
          label: 'Fit One logo',
          child: ClipRRect(
            borderRadius: Radii.heroBorder,
            child: Image.asset(
              'assets/icon/icon.png',
              width: 96,
              height: 96,
              cacheWidth: 288,
              errorBuilder: (_, _, _) => Container(
                width: 96,
                height: 96,
                color: colors.primary,
                child: Icon(
                  LucideIcons.flame,
                  color: colors.onPrimary,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.lg),
        Text(
          'Fit One',
          style: text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          'Track steps, food and water in one place.',
          style: text.headlineSmall,
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Made for Kerala: puttu to parotta, Manglish search, your watch and '
          'your gym, all in one app.',
          style: text.bodyLarge?.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: Gap.xl),
        feature(
          LucideIcons.utensils,
          fit.calories,
          'Eat well',
          'Kerala foods, calories and protein, and a diet that fits you.',
        ),
        feature(
          LucideIcons.footprints,
          fit.steps,
          'Move more',
          'Steps, water and move reminders, with your watch\'s data.',
        ),
        feature(
          LucideIcons.dumbbell,
          fit.accentText,
          'Get stronger',
          'Plan your week, log sets and see your progress.',
        ),
      ],
    );

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(gradient: fit.heroGradient),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                child: still
                    ? content
                    : content
                          .animate()
                          .fadeIn(
                            duration: Motion.medium,
                            curve: Motion.emphasizedDecelerate,
                          )
                          .slideY(
                            begin: 0.04,
                            end: 0,
                            duration: Motion.medium,
                            curve: Motion.emphasizedDecelerate,
                          ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.sm,
                Gap.lg,
                Gap.md,
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _next,
                      child: const Text('Get started'),
                    ),
                  ),
                  const SizedBox(height: Gap.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        LucideIcons.lock,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: Gap.xxs),
                      Flexible(
                        child: Text(
                          'Your data stays on this phone. Setup takes a minute.',
                          style: text.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAboutYouStep(BuildContext context) {
    final text = context.text;

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('About you', style: text.headlineMedium),
            SegmentedButton<UnitSystem>(
              segments: const [
                ButtonSegment(value: UnitSystem.metric, label: Text('Metric')),
                ButtonSegment(
                  value: UnitSystem.imperial,
                  label: Text('Imperial'),
                ),
              ],
              selected: {_units},
              onSelectionChanged: (s) => setState(() => _units = s.first),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'First name',
            hintText: 'Asha',
          ),
        ),
        const SizedBox(height: Gap.md),
        BirthDateField(
          value: _birthDate,
          ageText: (d) => '${_draftProfile.copyWith(birthDate: d).age} yrs',
          onChanged: (d) => setState(() {
            _birthDate = d;
            _birthYear = d.year;
          }),
        ),
        if (_birthDate == null) ...[
          const SizedBox(height: Gap.xxs),
          Text(
            'Used for your calorie and heart rate targets.',
            style: text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        Text('Sex (for BMR calculation)', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: BiologicalSex.values.map((s) {
            return ChoiceChip(
              label: Text(s.label),
              selected: _sex == s,
              onSelected: (_) => setState(() => _sex = s),
            );
          }).toList(),
        ),
        const SizedBox(height: Gap.md),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueAdjuster(
                  label: 'Height',
                  value: _heightCm,
                  min: HealthCalculators.minHeightCm,
                  max: HealthCalculators.maxHeightCm,
                  step: _units == UnitSystem.metric ? 1 : 2.54,
                  valueText: UnitConverter.formatHeight(_heightCm, _units),
                  inputText: _units == UnitSystem.metric
                      ? _heightCm.round().toString()
                      : (_heightCm / 2.54).round().toString(),
                  inputSuffix: _units == UnitSystem.metric ? 'cm' : 'in',
                  decimalInput: false,
                  parseInput: (t) {
                    final n = double.tryParse(t.trim().replaceAll(',', '.'));
                    if (n == null) return null;
                    return _units == UnitSystem.metric ? n : n * 2.54;
                  },
                  onChanged: (v) => setState(() => _heightCm = v),
                ),
                const SizedBox(height: Gap.xs),
                ValueAdjuster(
                  label: 'Weight',
                  value: _weightKg,
                  min: HealthCalculators.minWeightKg,
                  max: HealthCalculators.maxWeightKg,
                  step: _units == UnitSystem.metric
                      ? 0.5
                      : UnitConverter.lbToKg(1),
                  valueText: UnitConverter.formatWeight(_weightKg, _units),
                  inputText: _units == UnitSystem.metric
                      ? _weightKg.toStringAsFixed(1)
                      : UnitConverter.kgToLb(_weightKg).toStringAsFixed(1),
                  inputSuffix: _units == UnitSystem.metric ? 'kg' : 'lb',
                  parseInput: (t) {
                    final n = double.tryParse(t.trim().replaceAll(',', '.'));
                    if (n == null) return null;
                    return _units == UnitSystem.metric
                        ? n
                        : UnitConverter.lbToKg(n);
                  },
                  onChanged: (v) => setState(() => _weightKg = v),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoalStep(
    BuildContext context,
    NutritionPlan plan,
    NumberFormat numFmt,
  ) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;

    // Compact, so goal, pace, goal weight and the daily target all fit on
    // one phone screen without scrolling.
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.md),
      children: [
        Text('Your goal', style: text.headlineSmall),
        const SizedBox(height: Gap.xxs),
        Text(
          'Your daily calorie target updates as you choose.',
          style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            for (final goal in GoalType.values)
              ChoiceChip(
                label: Text(goal.short),
                selected: _goalType == goal,
                onSelected: (_) => setState(() {
                  _goalType = goal;
                  _goalPace = GoalPace.fitFor(goal, _goalPace);
                  _goalWeightKg = GoalWeight.suggest(
                    goal: goal,
                    weightKg: _weightKg,
                    heightCm: _heightCm,
                  );
                }),
              ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        // What the chosen goal means, in one line.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.sm,
            vertical: Gap.xs,
          ),
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.08),
            borderRadius: Radii.inputBorder,
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${_goalType.label}. ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: '${_goalType.subtitle}.'),
              ],
            ),
            style: text.bodySmall,
          ),
        ),
        if (_goalType != GoalType.maintain) ...[
          const SizedBox(height: Gap.xs),
          Text('Pace', style: text.titleSmall),
          const SizedBox(height: Gap.xxs),
          // One row; swipe sideways for more.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final pace in GoalPace.optionsFor(_goalType))
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.xs),
                    child: ChoiceChip(
                      label: Text(pace.labelFor(_goalType)),
                      selected: _goalPace == pace,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _goalPace = pace),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.sm),
          _buildGoalWeight(context),
        ],
        const SizedBox(height: Gap.sm),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.md,
            vertical: Gap.sm,
          ),
          decoration: BoxDecoration(
            gradient: fit.heroGradient,
            borderRadius: Radii.cardBorder,
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text('Daily target', style: text.titleSmall)),
                  Text(
                    numFmt.format(plan.targetCalories.round()),
                    style: text.headlineMedium,
                  ),
                  const SizedBox(width: Gap.xxs),
                  Text('kcal / day', style: text.labelSmall),
                ],
              ),
              if (plan.under18GuardApplied)
                Text(
                  'Maintenance targets are used automatically for users under 18.',
                  style: text.bodySmall?.copyWith(color: fit.accentText),
                )
              else if (plan.deficitCapped)
                Text(
                  'Capped at safe calorie floor for sustainable energy.',
                  style: text.bodySmall?.copyWith(color: fit.accentText),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The chosen goal weight, or a sensible default if none was set yet.
  double? get _effectiveGoalWeight => _goalType == GoalType.maintain
      ? null
      : (_goalWeightKg ??
            GoalWeight.suggest(
              goal: _goalType,
              weightKg: _weightKg,
              heightCm: _heightCm,
            ));

  GoalWeightCheck get _goalCheck {
    if (_goalType == GoalType.maintain) return const GoalWeightCheck();
    // No suggestion means nothing healthy to aim for (already at the lowest
    // healthy weight and losing): the check then says why.
    return GoalWeight.check(
      goal: _goalType,
      currentKg: _weightKg,
      goalKg: _effectiveGoalWeight ?? _weightKg,
      heightCm: _heightCm,
    );
  }

  Widget _buildGoalWeight(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final goalKg =
        _goalWeightKg ??
        GoalWeight.suggest(
          goal: _goalType,
          weightKg: _weightKg,
          heightCm: _heightCm,
        ) ??
        _weightKg;
    final check = _goalCheck;
    final weeks = GoalWeight.weeksToGoal(
      goal: _goalType,
      currentKg: _weightKg,
      goalKg: goalKg,
      pace: _goalPace,
    );
    final lose = _goalType.losing;
    final min = lose
        ? math.max(
            HealthCalculators.minWeightKg,
            GoalWeight.minHealthyKg(_heightCm) - 5,
          )
        : math.min(_weightKg + 0.5, HealthCalculators.maxWeightKg);
    final max = lose
        ? math.max(min + 0.5, _weightKg - 0.5)
        : HealthCalculators.maxWeightKg;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.md, Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueAdjuster(
              label: 'Goal weight',
              value: goalKg.clamp(min, max).toDouble(),
              min: min,
              max: max,
              step: _units == UnitSystem.metric ? 0.5 : UnitConverter.lbToKg(1),
              valueText: UnitConverter.formatWeight(goalKg, _units),
              inputText: _units == UnitSystem.metric
                  ? goalKg.toStringAsFixed(1)
                  : UnitConverter.kgToLb(goalKg).toStringAsFixed(1),
              inputSuffix: _units == UnitSystem.metric ? 'kg' : 'lb',
              parseInput: (t) {
                final n = double.tryParse(t.trim().replaceAll(',', '.'));
                if (n == null) return null;
                return _units == UnitSystem.metric
                    ? n
                    : UnitConverter.lbToKg(n);
              },
              onChanged: (v) => setState(() => _goalWeightKg = v),
            ),
            if (check.error != null)
              Text(
                check.error!,
                style: text.bodyMedium?.copyWith(color: colors.error),
              )
            else ...[
              if (weeks != null)
                Text(
                  'About $weeks weeks at this pace, around '
                  '${DateFormat.yMMM().format(DateTime.now().add(Duration(days: weeks * 7)))}.',
                  style: text.bodySmall,
                ),
              if (check.warning != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.xxs),
                  child: Text(
                    check.warning!,
                    style: text.bodyMedium?.copyWith(color: fit.warning),
                  ),
                ),
            ],
            Text(
              'Re-checked every time you log a new weight.',
              style: text.labelSmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityStep(BuildContext context) {
    final text = context.text;
    final colors = context.colors;

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text('Activity level', style: text.headlineMedium),
        const SizedBox(height: Gap.xs),
        Text(
          'Used to estimate your daily energy expenditure.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.md),
        ...ActivityLevel.values.map((level) {
          final selected = _activityLevel == level;
          return Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Card(
              child: InkWell(
                borderRadius: Radii.cardBorder,
                onTap: () => setState(() => _activityLevel = level),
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
            ),
          );
        }),
        const SizedBox(height: Gap.lg),
        Text('Food you usually eat (optional)', style: text.titleMedium),
        const SizedBox(height: Gap.xxs),
        Text(
          'Used to surface familiar meals first in food search.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: CuisinePreference.values.map((c) {
            return ChoiceChip(
              label: Text(c.label),
              selected: _cuisinePreference == c,
              onSelected: (_) => setState(() => _cuisinePreference = c),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildPermissionsStep(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text('Connect sensors and reminders', style: text.headlineMedium),
        const SizedBox(height: Gap.xs),
        Text(
          'Optional. If you choose Not now, manual logging always works.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.md),
        _PermissionRationaleCard(
          icon: LucideIcons.footprints,
          color: fit.steps,
          title: 'Activity and motion',
          description:
              'Counts daily steps and checks stillness while the app is open.',
          granted: _activityGranted,
          onAllow: () async {
            final ok = await SensorHealthService.instance
                .requestActivityPermission();
            if (mounted) setState(() => _activityGranted = ok);
          },
          onNotNow: () => setState(() => _activityGranted = false),
        ),
        const SizedBox(height: Gap.sm),
        _PermissionRationaleCard(
          icon: LucideIcons.bell,
          color: fit.accentText,
          title: 'Notifications',
          description: 'Sends hydration nudges during waking hours and rest timer alerts.',
          granted: _notificationsGranted,
          onAllow: () async {
            final ok = await NotificationService.instance.requestPermissions();
            if (mounted) setState(() => _notificationsGranted = ok);
          },
          onNotNow: () => setState(() => _notificationsGranted = false),
        ),
        const SizedBox(height: Gap.sm),
        _PermissionRationaleCard(
          icon: LucideIcons.heartPulse,
          color: fit.water,
          title: 'Health Connect and Apple Health',
          description:
              'Reads your step history and weight securely (read-only access).',
          granted: _healthGranted,
          onAllow: () async {
            final ok = await SensorHealthService.instance
                .requestHealthAuthorization();
            if (mounted) setState(() => _healthGranted = ok);
          },
          onNotNow: () => setState(() => _healthGranted = false),
        ),
      ],
    );
  }

  Widget _buildSummaryStep(
    BuildContext context,
    NutritionPlan plan,
    NumberFormat numFmt,
  ) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text('Your daily plan', style: text.headlineMedium),
        const SizedBox(height: Gap.xs),
        Text(
          'Tap any section to adjust before starting.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.md),
        _SummaryRowCard(
          icon: LucideIcons.flame,
          color: fit.calories,
          title: 'Calories target',
          value: '${numFmt.format(plan.targetCalories.round())} kcal',
          subtitle:
              'P ${plan.proteinGrams.round()} g, C ${plan.carbsGrams.round()} g, F ${plan.fatGrams.round()} g',
          onEdit: () => _goToStep(2),
        ),
        if (_effectiveGoalWeight != null) ...[
          const SizedBox(height: Gap.sm),
          _SummaryRowCard(
            icon: LucideIcons.scale,
            color: fit.accentText,
            title: 'Goal weight',
            value: UnitConverter.formatWeight(_effectiveGoalWeight!, _units),
            subtitle:
                'From ${UnitConverter.formatWeight(_weightKg, _units)} now',
            onEdit: () => _goToStep(2),
          ),
        ],
        const SizedBox(height: Gap.sm),
        _SummaryRowCard(
          icon: LucideIcons.droplets,
          color: fit.water,
          title: 'Water target',
          value: UnitConverter.formatWater(plan.waterGoalMl, _units),
          subtitle: 'Based on your body weight',
          onEdit: () => _goToStep(1),
        ),
        const SizedBox(height: Gap.sm),
        _SummaryRowCard(
          icon: LucideIcons.footprints,
          color: fit.steps,
          title: 'Daily steps target',
          value: '${numFmt.format(10000)} steps',
          subtitle: _activityLevel.label,
          onEdit: () => _goToStep(3),
        ),
        const SizedBox(height: Gap.lg),
        Container(
          padding: Insets.card,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: Radii.cardBorder,
          ),
          child: Text(
            'Fit One gives general wellness guidance, not medical advice.',
            style: text.bodyMedium,
          ),
        ),
      ],
    );
  }
}

class _PermissionRationaleCard extends StatelessWidget {
  const _PermissionRationaleCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
    required this.granted,
    required this.onAllow,
    required this.onNotNow,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String description;
  final bool granted;
  final VoidCallback onAllow;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(child: Text(title, style: text.titleMedium)),
                if (granted)
                  Icon(LucideIcons.circleCheck, color: fit.success, size: 20),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(description, style: text.bodyMedium),
            const SizedBox(height: Gap.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onNotNow, child: const Text('Not now')),
                const SizedBox(width: Gap.xs),
                FilledButton.tonal(
                  onPressed: onAllow,
                  child: Text(granted ? 'Allowed' : 'Allow'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRowCard extends StatelessWidget {
  const _SummaryRowCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.onEdit,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String value;
  final String subtitle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.xs,
        ),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(title, style: text.titleMedium),
        subtitle: Text('$value — $subtitle', style: text.bodyMedium),
        trailing: IconButton(
          tooltip: 'Edit $title',
          onPressed: onEdit,
          icon: const Icon(LucideIcons.pencil, size: 18),
        ),
      ),
    );
  }
}
