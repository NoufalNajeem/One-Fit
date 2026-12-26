import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/diet_planner.dart';
import 'package:fit_one/core/utils/goal_weight.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/profile_edit.dart';
import 'package:fit_one/core/utils/recomp_calculator.dart';
import 'package:fit_one/features/progress/weekly_check_in_card.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/diet_test_data.dart';

/// Round 43: every goal, pace, sex, activity and body size through the
/// whole calculation chain, looking for any place the logic breaks.
void main() {
  UserProfile person({
    required GoalType goal,
    GoalPace pace = GoalPace.moderate,
    BiologicalSex sex = BiologicalSex.male,
    ActivityLevel activity = ActivityLevel.moderate,
    double w = 70,
    double h = 170,
    int age = 26,
    BodyGoal? bodyGoal,
  }) => UserProfile.initial().copyWith(
    name: 'Test',
    sex: sex,
    birthYear: 2026 - age,
    weightKg: w,
    heightCm: h,
    goalType: goal,
    goalPace: pace,
    activityLevel: activity,
    bodyGoal: bodyGoal,
    onboardingComplete: true,
  );

  // What each goal's protein line must say.
  const reasonFor = {
    GoalType.lose: 'Weight-loss',
    GoalType.fatLoss: 'Fat loss while keeping muscle',
    GoalType.maintain: '',
    GoalType.gain: 'Muscle-gain',
    GoalType.weightGain: 'Weight gain',
  };

  test('calories, macros and protein are right for every combination', () {
    var checked = 0;
    for (final goal in GoalType.values) {
      for (final pace
          in GoalPace.optionsFor(goal).isEmpty
              ? [GoalPace.moderate]
              : GoalPace.optionsFor(goal)) {
        for (final sex in BiologicalSex.values) {
          for (final activity in ActivityLevel.values) {
            for (final (w, h) in [
              (45.0, 160.0),
              (62.0, 165.0),
              (78.0, 175.0),
              (110.0, 172.0),
            ]) {
              final p = person(
                goal: goal,
                pace: pace,
                sex: sex,
                activity: activity,
                w: w,
                h: h,
              );
              final plan = HealthCalculators.buildNutritionPlan(
                p,
                currentYear: 2026,
              );
              final tag =
                  '${goal.name}/${pace.name}/${sex.name}/${activity.name}/$w';
              checked++;
              // Direction and size of the calorie change.
              if (goal.losing) {
                expect(
                  plan.targetCalories,
                  lessThanOrEqualTo(plan.tdee),
                  reason: tag,
                );
                final share = HealthCalculators.maxDeficitShare(goal);
                expect(
                  plan.targetCalories >= plan.tdee * share - 0.5 ||
                      plan.targetCalories >= plan.bmr - 0.5,
                  isTrue,
                  reason: '$tag deficit too big',
                );
                expect(
                  plan.targetCalories,
                  greaterThanOrEqualTo(plan.tdee - pace.kcalFor(goal) - 0.5),
                  reason: tag,
                );
              } else if (goal.gaining) {
                expect(
                  plan.targetCalories - plan.tdee,
                  closeTo(pace.kcalFor(goal), 0.5),
                  reason: tag,
                );
              } else {
                expect(
                  plan.targetCalories,
                  closeTo(plan.tdee, 0.5),
                  reason: tag,
                );
              }
              // Macros add up to the target and nothing is negative.
              final kcal =
                  plan.proteinGrams * 4 +
                  plan.carbsGrams * 4 +
                  plan.fatGrams * 9;
              expect(plan.carbsGrams, greaterThanOrEqualTo(0), reason: tag);
              expect(kcal, closeTo(plan.targetCalories, 2), reason: tag);
              // The protein line names this goal.
              final want = reasonFor[goal]!;
              if (want.isNotEmpty) {
                expect(plan.proteinPlan.reason, contains(want), reason: tag);
              } else {
                expect(
                  plan.proteinPlan.reason,
                  isNot(contains('Fat loss')),
                  reason: tag,
                );
              }
              expect(
                plan.proteinGrams,
                inInclusiveRange(
                  plan.proteinPlan.minGrams - 0.01,
                  plan.proteinPlan.maxGrams + 0.01,
                ),
                reason: tag,
              );
            }
          }
        }
      }
    }
    expect(checked, greaterThan(500));
  });

  test('protein changes with the goal (the calculator bug)', () {
    double factor(GoalType g) => HealthCalculators.buildNutritionPlan(
      // A stale Recomp cut must not leak into the other goals.
      person(goal: g, bodyGoal: BodyGoal.cut),
      currentYear: 2026,
    ).proteinPlan.factorUsed;
    final byGoal = {for (final g in GoalType.values) g: factor(g)};
    expect(byGoal[GoalType.fatLoss], 2.1);
    expect(byGoal[GoalType.lose], 1.8);
    expect(byGoal[GoalType.gain], 1.8);
    expect(byGoal[GoalType.weightGain], 1.6);
    expect(byGoal[GoalType.maintain], 1.4);
  });

  test('a Recomp goal only counts when it matches the goal', () {
    expect(
      HealthCalculators.bodyGoalFor(
        person(goal: GoalType.fatLoss, bodyGoal: BodyGoal.cut),
      ),
      BodyGoal.cut,
    );
    expect(
      HealthCalculators.bodyGoalFor(
        person(goal: GoalType.gain, bodyGoal: BodyGoal.cut),
      ),
      isNull,
    );
    expect(
      HealthCalculators.bodyGoalFor(
        person(goal: GoalType.maintain, bodyGoal: BodyGoal.recomp),
      ),
      BodyGoal.recomp,
    );
    expect(
      HealthCalculators.bodyGoalFor(
        person(goal: GoalType.weightGain, bodyGoal: BodyGoal.leanBulk),
      ),
      isNull,
    );
  });

  test('older "Lose weight + Recomp cut" profiles load as Lose fat', () {
    final old = person(
      goal: GoalType.lose,
      pace: GoalPace.steady,
      bodyGoal: BodyGoal.cut,
    ).toMap();
    final loaded = UserProfile.fromMap(old);
    expect(loaded.goalType, GoalType.fatLoss);
    expect(loaded.goalPace, GoalPace.moderate);
    final plain = UserProfile.fromMap(person(goal: GoalType.lose).toMap());
    expect(plain.goalType, GoalType.lose);
  });

  test('goal weights: suggested, valid, reachable for every goal and size', () {
    for (final goal in GoalType.values.where((g) => g != GoalType.maintain)) {
      for (final (w, h) in [
        (48.0, 165.0),
        (60.0, 160.0),
        (72.0, 172.0),
        (95.0, 175.0),
      ]) {
        final suggested = GoalWeight.suggest(
          goal: goal,
          weightKg: w,
          heightCm: h,
        );
        final underweight = w / ((h / 100) * (h / 100)) < 18.5;
        if (goal.losing && underweight) {
          // Nothing healthy to lose: no suggestion, and a clear message.
          expect(suggested, isNull, reason: '${goal.name}/$w/$h');
          expect(
            GoalWeight.check(
              goal: goal,
              currentKg: w,
              goalKg: w - 2,
              heightCm: h,
            ).error,
            contains('not advised'),
          );
          continue;
        }
        final s = suggested!;
        final tag = '${goal.name}/$w/$h -> $s';
        expect(goal.losing ? s < w : s > w, isTrue, reason: tag);
        expect(
          GoalWeight.check(
            goal: goal,
            currentKg: w,
            goalKg: s,
            heightCm: h,
          ).error,
          isNull,
          reason: tag,
        );
        for (final pace in GoalPace.optionsFor(goal)) {
          final weeks = GoalWeight.weeksToGoal(
            goal: goal,
            currentKg: w,
            goalKg: s,
            pace: pace,
          );
          expect(weeks, isNotNull, reason: tag);
          expect(weeks!, greaterThan(0), reason: tag);
        }
        expect(
          GoalWeight.reached(goal: goal, currentKg: s, goalKg: s),
          isTrue,
          reason: tag,
        );
      }
    }
  });

  test('switching between any two goals keeps the profile consistent', () {
    for (final from in GoalType.values) {
      for (final to in GoalType.values) {
        final start = ProfileEdit.normalise(
          person(goal: GoalType.maintain),
          person(goal: from, pace: GoalPace.steady),
        );
        final next = ProfileEdit.normalise(start, start.copyWith(goalType: to));
        final tag = '${from.name} -> ${to.name}';
        expect(
          GoalPace.optionsFor(to).isEmpty ||
              GoalPace.optionsFor(to).contains(next.goalPace),
          isTrue,
          reason: tag,
        );
        if (to == GoalType.maintain) {
          expect(next.goalWeightKg, isNull, reason: tag);
        } else {
          expect(next.goalWeightKg, isNotNull, reason: tag);
          expect(
            GoalWeight.check(
              goal: to,
              currentKg: next.weightKg,
              goalKg: next.goalWeightKg!,
              heightCm: next.heightCm,
            ).error,
            isNull,
            reason: tag,
          );
        }
        // The Recomp goal never points another way than the goal.
        final bg = next.bodyGoal;
        if (bg != null) {
          expect(HealthCalculators.bodyGoalFor(next), bg, reason: tag);
        }
        // Saving again changes nothing.
        expect(
          ProfileEdit.normalise(next, next).toMap(),
          next.toMap(),
          reason: '$tag idempotent',
        );
        // Weekly check-in reads the same direction.
        final checkIn = checkInGoalFor(next);
        if (to.losing) expect(checkIn, BodyGoal.cut, reason: tag);
        if (to.gaining) expect(checkIn, BodyGoal.leanBulk, reason: tag);
      }
    }
  });

  test('every Recomp goal sets a matching goal and protein', () {
    for (final bg in BodyGoal.values) {
      final p = RecompCalculator.applyGoalToProfile(
        person(goal: GoalType.maintain),
        bg,
      );
      final plan = HealthCalculators.buildNutritionPlan(p, currentYear: 2026);
      expect(HealthCalculators.bodyGoalFor(p), bg, reason: bg.name);
      final (_, target, _) = RecompCalculator.proteinFactors(bg);
      expect(plan.proteinPlan.factorUsed, target, reason: bg.name);
    }
  });

  test('diet plans build near the target for every goal', () {
    final catalog = loadDietCatalog();
    final byId = {for (final f in catalog) f.id: f};
    for (final goal in GoalType.values) {
      for (final pattern in [DietPattern.nonveg, DietPattern.veg]) {
        final p = person(
          goal: goal,
          pace: GoalPace.moderate,
          w: goal == GoalType.weightGain ? 52 : 74,
        );
        final t = DietTargets.fromPlan(
          HealthCalculators.buildNutritionPlan(p, currentYear: 2026),
        );
        final plan = DietPlanner.build(
          targets: t,
          prefs: DietPreferences(pattern: pattern),
          catalog: catalog,
        );
        final tot = DietPlanner.planTotals(plan, byId);
        expect(
          tot.kcal,
          inInclusiveRange(t.kcal * 0.9, t.kcal * 1.1),
          reason:
              '${goal.name}/${pattern.name}: ${tot.kcal.round()} vs ${t.kcal.round()}',
        );
      }
    }
  });

  test('under 18 always maintains, whatever the goal', () {
    for (final goal in GoalType.values) {
      final plan = HealthCalculators.buildNutritionPlan(
        person(goal: goal, age: 16, w: 55, h: 165),
        currentYear: 2026,
      );
      expect(plan.targetCalories, closeTo(plan.tdee, 0.5), reason: goal.name);
      expect(
        plan.under18GuardApplied,
        goal != GoalType.maintain,
        reason: goal.name,
      );
    }
  });

  test('losing at the lowest healthy weight is blocked with a reason', () {
    final thin = person(goal: GoalType.lose, w: 45, h: 165);
    expect(ProfileEdit.validate(thin), contains('not advised'));
    expect(
      ProfileEdit.validate(thin.copyWith(goalType: GoalType.fatLoss)),
      contains('not advised'),
    );
    expect(
      ProfileEdit.validate(thin.copyWith(goalType: GoalType.weightGain)),
      isNull,
    );
    expect(
      ProfileEdit.validate(thin.copyWith(goalType: GoalType.maintain)),
      isNull,
    );
  });
}
