import 'dart:math' as math;

import '../models/fitness_models.dart';
import 'goal_weight.dart';
import 'health_calculators.dart';
import 'workout_analytics.dart';

/// Where the user is starting from, judged with South Asian cut-offs
/// (BMI 23 overweight / 25 obese; waist 90 cm men, 80 cm women).
enum BodyShape {
  underweight('Underweight'),
  lean('Lean'),
  skinnyFat('Skinny-fat'),
  overfat('Carrying extra fat'),
  athletic('Solid build');

  const BodyShape(this.label);
  final String label;
}

class BodyAssessment {
  const BodyAssessment({
    required this.bmi,
    required this.shape,
    required this.recommendedGoal,
    required this.headline,
    required this.explanation,
    this.waistToHeight,
    this.waistCm,
    this.bodyFatPct,
    this.bodyFatIsEstimate = true,
    this.fatMassKg,
    this.leanMassKg,
  });

  final double bmi;

  /// Null when there is not enough information (no waist or body-fat value).
  final BodyShape? shape;
  final BodyGoal recommendedGoal;
  final String headline;
  final String explanation;
  final double? waistToHeight;
  final double? waistCm;
  final double? bodyFatPct;
  final bool bodyFatIsEstimate;
  final double? fatMassKg;
  final double? leanMassKg;
}

/// Weekly training advice for a [BodyGoal].
class RecompTrainingAdvice {
  const RecompTrainingAdvice({
    required this.sessionsPerWeek,
    required this.splitId,
    required this.splitName,
    required this.setsPerMuscleWeek,
    required this.repRange,
    required this.stepsPerDay,
    required this.expectedRate,
    required this.tips,
  });

  final int sessionsPerWeek;

  /// Matches `SplitProgramTemplate.id` from [WorkoutAnalytics].
  final String splitId;
  final String splitName;
  final String setsPerMuscleWeek;
  final String repRange;
  final int stepsPerDay;
  final String expectedRate;
  final List<String> tips;
}

enum CheckInVerdict {
  needMoreData('Not enough data yet'),
  onTrack('On track'),
  recompWorking('Recomposition is working'),
  tooFast('Losing too fast'),
  stalled('Progress has stalled'),
  wrongDirection('Heading the wrong way');

  const CheckInVerdict(this.label);
  final String label;
}

class CheckInResult {
  const CheckInResult({
    required this.verdict,
    required this.message,
    this.calorieAdjustment = 0,
    this.weightChangePctPerWeek,
    this.waistChangeCm,
    this.strengthChangePct,
  });

  final CheckInVerdict verdict;
  final String message;

  /// Suggested change to the daily calorie target (kcal, negative = eat less).
  final int calorieAdjustment;
  final double? weightChangePctPerWeek;
  final double? waistChangeCm;
  final double? strengthChangePct;
}

class RecompCalculator {
  RecompCalculator._();

  static const double asianOverweightBmi = 23;
  static const double asianObeseBmi = 25;
  static const double waistCutoffMaleCm = 90;
  static const double waistCutoffFemaleCm = 80;
  static const double waistCutoffUnspecifiedCm = 85;

  static double waistCutoffCm(BiologicalSex sex) => switch (sex) {
        BiologicalSex.male => waistCutoffMaleCm,
        BiologicalSex.female => waistCutoffFemaleCm,
        BiologicalSex.preferNotToSay => waistCutoffUnspecifiedCm,
      };

  /// Body-fat percentage above which fat is considered high.
  static double highBodyFatPct(BiologicalSex sex) => switch (sex) {
        BiologicalSex.male => 25,
        BiologicalSex.female => 32,
        BiologicalSex.preferNotToSay => 28,
      };

  static double bmi(double weightKg, double heightCm) {
    final h = HealthCalculators.clampHeightCm(heightCm) / 100;
    return HealthCalculators.clampWeightKg(weightKg) / (h * h);
  }

  /// US Navy circumference method. Roughly +/-3-4 percentage points, so it is
  /// shown as an estimate and best used to watch the trend, not the number.
  /// Returns null when the inputs cannot produce a sensible value.
  static double? navyBodyFatPct({
    required BiologicalSex sex,
    required double heightCm,
    required double waistCm,
    required double neckCm,
    double? hipCm,
  }) {
    double? maleFormula() {
      final diff = waistCm - neckCm;
      if (diff <= 0) return null;
      return 495 /
              (1.0324 -
                  0.19077 * _log10(diff) +
                  0.15456 * _log10(heightCm)) -
          450;
    }

    double? femaleFormula() {
      if (hipCm == null) return null;
      final sum = waistCm + hipCm - neckCm;
      if (sum <= 0) return null;
      return 495 /
              (1.29579 -
                  0.35004 * _log10(sum) +
                  0.22100 * _log10(heightCm)) -
          450;
    }

    final double? raw = switch (sex) {
      BiologicalSex.male => maleFormula(),
      BiologicalSex.female => femaleFormula(),
      BiologicalSex.preferNotToSay => () {
          final m = maleFormula();
          final f = femaleFormula();
          return (m != null && f != null) ? (m + f) / 2 : null;
        }(),
    };
    if (raw == null || raw.isNaN || raw.isInfinite) return null;
    return raw.clamp(3.0, 60.0).toDouble();
  }

  static double _log10(double x) => math.log(x) / math.ln10;

  /// Newest value of each field across all entries, so a waist-only update
  /// today still keeps the neck/hip logged earlier. Null if there are none.
  static BodyMeasurement? latestMerged(List<BodyMeasurement> entries) {
    if (entries.isEmpty) return null;
    final sorted = [...entries]..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    double? pick(double? Function(BodyMeasurement) f) {
      for (final e in sorted.reversed) {
        final v = f(e);
        if (v != null) return v;
      }
      return null;
    }

    final last = sorted.last;
    return BodyMeasurement(
      dateKey: last.dateKey,
      recordedAt: last.recordedAt,
      waistCm: pick((e) => e.waistCm),
      neckCm: pick((e) => e.neckCm),
      hipCm: pick((e) => e.hipCm),
      chestCm: pick((e) => e.chestCm),
      armCm: pick((e) => e.armCm),
      thighCm: pick((e) => e.thighCm),
      bodyFatPct: pick((e) => e.bodyFatPct),
    );
  }

  /// First moment at or after [now] that falls on [weekday] (DateTime.monday
  /// to sunday) at [hour]:00 local time. Used to schedule the weekly check-in.
  static DateTime nextWeeklyOccurrence(
    DateTime now, {
    required int weekday,
    required int hour,
  }) {
    var offset = (weekday - now.weekday) % 7;
    var candidate = DateTime(now.year, now.month, now.day + offset, hour);
    if (!candidate.isAfter(now)) {
      offset += 7;
      candidate = DateTime(now.year, now.month, now.day + offset, hour);
    }
    return candidate;
  }

  /// Weigh-in closest to [date] within [maxDays], or null.
  static WeightEntry? weightNear(
    List<WeightEntry> entries,
    DateTime date, {
    int maxDays = 7,
  }) {
    WeightEntry? best;
    var bestGap = maxDays * 24 + 1;
    for (final e in entries) {
      final gap = e.recordedAt.difference(date).inHours.abs();
      if (gap <= maxDays * 24 && gap < bestGap) {
        best = e;
        bestGap = gap;
      }
    }
    return best;
  }

  /// Waist reading closest to [date] within [maxDays], or null.
  static double? waistNear(
    List<BodyMeasurement> entries,
    DateTime date, {
    int maxDays = 7,
  }) {
    double? best;
    var bestGap = maxDays * 24 + 1;
    for (final m in entries) {
      if (m.waistCm == null) continue;
      final gap = m.recordedAt.difference(date).inHours.abs();
      if (gap <= maxDays * 24 && gap < bestGap) {
        best = m.waistCm;
        bestGap = gap;
      }
    }
    return best;
  }

  /// Works out the starting point from the profile and the latest
  /// measurements. [measurement] may be null or partial.
  static BodyAssessment assess({
    required UserProfile profile,
    BodyMeasurement? measurement,
  }) {
    final bmiValue = bmi(profile.weightKg, profile.heightCm);
    final height = HealthCalculators.clampHeightCm(profile.heightCm);
    final waist = measurement?.waistCm;
    final whtr = waist != null ? waist / height : null;

    double? bodyFat = measurement?.bodyFatPct;
    var bodyFatIsEstimate = false;
    if (bodyFat == null && waist != null && measurement?.neckCm != null) {
      bodyFat = navyBodyFatPct(
        sex: profile.sex,
        heightCm: height,
        waistCm: waist,
        neckCm: measurement!.neckCm!,
        hipCm: measurement.hipCm,
      );
      bodyFatIsEstimate = true;
    }
    final weight = HealthCalculators.clampWeightKg(profile.weightKg);
    final fatMass = bodyFat != null ? weight * bodyFat / 100 : null;
    final leanMass = fatMass != null ? weight - fatMass : null;

    final fatHigh = (waist != null && waist >= waistCutoffCm(profile.sex)) ||
        (whtr != null && whtr >= 0.5) ||
        (bodyFat != null && bodyFat >= highBodyFatPct(profile.sex));
    final haveFatSignal = waist != null || bodyFat != null;

    BodyAssessment build(
      BodyShape? shape,
      BodyGoal goal,
      String headline,
      String explanation,
    ) =>
        BodyAssessment(
          bmi: bmiValue,
          shape: shape,
          recommendedGoal: goal,
          headline: headline,
          explanation: explanation,
          waistToHeight: whtr,
          waistCm: waist,
          bodyFatPct: bodyFat,
          bodyFatIsEstimate: bodyFatIsEstimate,
          fatMassKg: fatMass,
          leanMassKg: leanMass,
        );

    if (bmiValue < 18.5) {
      return build(
        BodyShape.underweight,
        BodyGoal.leanBulk,
        'Underweight: build size first',
        'Your BMI is under 18.5. Eating a little above maintenance and lifting '
            'progressively will add muscle and weight safely. Cutting is not advised.',
      );
    }

    if (!haveFatSignal) {
      final goal = bmiValue >= asianOverweightBmi
          ? BodyGoal.cut
          : BodyGoal.recomp;
      return build(
        null,
        goal,
        'Add your waist to see your starting point',
        'BMI alone cannot tell a lean person from a skinny-fat one. Measure your '
            'waist at the navel (and neck for a body-fat estimate) to get a '
            'proper recommendation.',
      );
    }

    if (bmiValue < asianOverweightBmi) {
      if (fatHigh) {
        return build(
          BodyShape.skinnyFat,
          BodyGoal.recomp,
          'Skinny-fat: normal weight, extra fat around the waist',
          'Your weight looks normal but your waist or body fat is high for your '
              'frame, so there is little muscle under the fat. Losing weight would '
              'make you smaller, not leaner. The best route is to lift with '
              'progressive overload, eat enough protein at about maintenance '
              'calories, and let the waist shrink while strength rises.',
        );
      }
      return build(
        BodyShape.lean,
        BodyGoal.leanBulk,
        'Lean: ready to build muscle',
        'Your waist and weight are in a healthy range. A small calorie surplus '
            'with progressive lifting will add muscle with little fat.',
      );
    }

    if (bmiValue >= asianObeseBmi && fatHigh) {
      return build(
        BodyShape.overfat,
        BodyGoal.cut,
        'Extra fat to lose, keep the muscle',
        'Your BMI and waist are above the healthy range for South Asians. A '
            'steady deficit with high protein and heavy lifting removes fat while '
            'protecting the muscle you have.',
      );
    }
    if (fatHigh) {
      return build(
        BodyShape.overfat,
        BodyGoal.recomp,
        'Slightly overweight with a high waist',
        'A gentle approach works well: eat near maintenance with high protein, '
            'lift progressively and walk daily. The waist should drop while '
            'strength climbs. Switch to a steady deficit if the waist stalls.',
      );
    }
    return build(
      BodyShape.athletic,
      BodyGoal.recomp,
      'Solid build, waist in a healthy range',
      'Your weight is higher than average but your waist is fine, which usually '
          'means good muscle mass. Recomposition at maintenance suits you.',
    );
  }

  /// Returns [profile] configured for [goal] so the calorie plan, protein
  /// plan and Nutrition tab all agree with the Recomp tab.
  static UserProfile applyGoalToProfile(UserProfile profile, BodyGoal goal) {
    final bmiValue = bmi(profile.weightKg, profile.heightCm);
    final base = switch (goal) {
      BodyGoal.cut => profile.copyWith(
          bodyGoal: goal,
          goalType: GoalType.lose,
          goalPace:
              bmiValue >= asianObeseBmi ? GoalPace.moderate : GoalPace.mild,
        ),
      BodyGoal.recomp => profile.copyWith(
          bodyGoal: goal,
          goalType: GoalType.maintain,
        ),
      BodyGoal.leanBulk => profile.copyWith(
          bodyGoal: goal,
          goalType: GoalType.gain,
          goalPace: GoalPace.mild,
        ),
    };
    // A new goal starts clean: no old weekly tweak, and a goal weight that
    // matches the new direction (none for maintenance).
    final suggested = GoalWeight.suggest(
      goal: base.goalType,
      weightKg: base.weightKg,
      heightCm: base.heightCm,
    );
    final keepGoalWeight = base.goalType != GoalType.maintain &&
        base.goalWeightKg != null &&
        GoalWeight.check(
          goal: base.goalType,
          currentKg: base.weightKg,
          goalKg: base.goalWeightKg!,
          heightCm: base.heightCm,
        ).isValid;
    return base.copyWith(
      calorieAdjustmentKcal: 0,
      clearGoalWeight: base.goalType == GoalType.maintain,
      goalWeightKg: keepGoalWeight ? null : suggested,
    );
  }

  /// Protein factors in g per kg of reference weight: (min, target, max).
  static (double, double, double) proteinFactors(BodyGoal goal) =>
      switch (goal) {
        BodyGoal.cut => (1.8, 2.1, 2.4),
        BodyGoal.recomp => (1.8, 2.0, 2.2),
        BodyGoal.leanBulk => (1.6, 1.8, 2.2),
      };

  static RecompTrainingAdvice trainingAdvice(BodyGoal goal) {
    switch (goal) {
      case BodyGoal.cut:
        return const RecompTrainingAdvice(
          sessionsPerWeek: 4,
          splitId: 'split_upper_lower',
          splitName: 'Upper / Lower',
          setsPerMuscleWeek: '10-14 hard sets',
          repRange: '6-12 reps on main lifts, keep weights heavy',
          stepsPerDay: 10000,
          expectedRate: 'Lose about 0.25-0.75% of body weight a week',
          tips: [
            'Do not drop the weight on the bar. Keeping strength is the signal that you are keeping muscle.',
            'Protein at every meal: egg, fish, chicken, curd, kadala, soya.',
            'Walk 8-10k steps daily instead of adding more hard cardio.',
            'Sleep 7-8 hours. Short sleep makes you lose more muscle and less fat.',
            'Take a 1-week break at maintenance every 6-8 weeks.',
          ],
        );
      case BodyGoal.recomp:
        return const RecompTrainingAdvice(
          sessionsPerWeek: 3,
          splitId: 'split_full_body',
          splitName: 'Full body, 3 days',
          setsPerMuscleWeek: '10-16 hard sets',
          repRange: '6-12 reps, add a rep or 2.5 kg whenever you can',
          stepsPerDay: 8000,
          expectedRate: 'Weight stays about the same; waist drops about 1 cm a month while strength rises',
          tips: [
            'Progressive overload is the whole plan. Log every set and beat last week.',
            'Hit your protein target every day, spread across 3-4 meals.',
            'Eat at maintenance on training days. A slightly lower intake on rest days is fine.',
            'Do not judge by the scale alone. Track your waist, your lifts and how your clothes fit.',
            'Be patient: visible change takes 8-12 weeks of steady work.',
          ],
        );
      case BodyGoal.leanBulk:
        return const RecompTrainingAdvice(
          sessionsPerWeek: 4,
          splitId: 'split_upper_lower',
          splitName: 'Upper / Lower',
          setsPerMuscleWeek: '12-18 hard sets',
          repRange: '6-12 reps on compound lifts, 10-15 on isolation',
          stepsPerDay: 7000,
          expectedRate: 'Gain about 0.1-0.4% of body weight a week',
          tips: [
            'Keep the surplus small. Gaining faster than 0.5% a week is mostly fat.',
            'Eat 4-5 times a day if appetite is low; add ghee, banana, milk, peanuts.',
            'Train each muscle about twice a week.',
            'If the waist grows more than 2 cm in a month, trim 150 kcal.',
          ],
        );
    }
  }

  /// Average % change of estimated 1RM across lifts, comparing the older half
  /// of the last [windowDays] days with the newer half. Warm-up sets are
  /// ignored. Returns null when no lift appears in both halves.
  static double? strengthTrendPct({
    required List<WorkoutSession> sessions,
    required DateTime now,
    int windowDays = 28,
  }) {
    final start = now.subtract(Duration(days: windowDays));
    final mid = now.subtract(Duration(days: windowDays ~/ 2));
    final older = <String, double>{};
    final newer = <String, double>{};

    for (final session in sessions) {
      if (session.startedAt.isBefore(start) || session.startedAt.isAfter(now)) {
        continue;
      }
      final bucket = session.startedAt.isBefore(mid) ? older : newer;
      for (final log in session.setLogs) {
        final w = log.weightKg ?? 0;
        if (!log.completed ||
            log.setType == SetType.warmup ||
            log.isTimed ||
            w <= 0 ||
            log.reps <= 0) {
          continue;
        }
        final e1rm = WorkoutAnalytics.calculateE1rm(w, log.reps);
        if (e1rm > (bucket[log.exerciseId] ?? 0)) {
          bucket[log.exerciseId] = e1rm;
        }
      }
    }

    final changes = <double>[];
    for (final id in older.keys) {
      final before = older[id]!;
      final after = newer[id];
      if (after != null && before > 0) {
        changes.add((after - before) / before * 100);
      }
    }
    if (changes.isEmpty) return null;
    return changes.reduce((a, b) => a + b) / changes.length;
  }

  /// Least-squares slope of body weight in kg per week over the last
  /// [windowDays] days. Needs at least two weigh-ins at least [minSpanDays]
  /// apart; otherwise null.
  static double? weightSlopeKgPerWeek({
    required List<WeightEntry> entries,
    required DateTime now,
    int windowDays = 28,
    int minSpanDays = 10,
  }) {
    final start = now.subtract(Duration(days: windowDays));
    final inWindow = entries
        .where((e) => !e.recordedAt.isBefore(start) && !e.recordedAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    if (inWindow.length < 2) return null;
    final spanDays =
        inWindow.last.recordedAt.difference(inWindow.first.recordedAt).inHours /
            24;
    if (spanDays < minSpanDays) return null;

    final t0 = inWindow.first.recordedAt;
    final xs = inWindow
        .map((e) => e.recordedAt.difference(t0).inHours / 24.0)
        .toList();
    final ys = inWindow.map((e) => e.weightKg).toList();
    final n = xs.length;
    final meanX = xs.reduce((a, b) => a + b) / n;
    final meanY = ys.reduce((a, b) => a + b) / n;
    var num = 0.0;
    var den = 0.0;
    for (var i = 0; i < n; i++) {
      num += (xs[i] - meanX) * (ys[i] - meanY);
      den += (xs[i] - meanX) * (xs[i] - meanX);
    }
    if (den == 0) return null;
    return num / den * 7;
  }

  /// Change in waist (cm) between the first and last measurement in the
  /// window, or null if fewer than two readings at least 7 days apart.
  static double? waistChangeCm({
    required List<BodyMeasurement> measurements,
    required DateTime now,
    int windowDays = 28,
  }) {
    final start = now.subtract(Duration(days: windowDays));
    final list = measurements
        .where((m) =>
            m.waistCm != null &&
            !m.recordedAt.isBefore(start) &&
            !m.recordedAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    if (list.length < 2) return null;
    if (list.last.recordedAt.difference(list.first.recordedAt).inDays < 7) {
      return null;
    }
    return list.last.waistCm! - list.first.waistCm!;
  }

  /// Weekly check-in: combines scale trend, waist trend and strength trend.
  static CheckInResult evaluateCheckIn({
    required BodyGoal goal,
    required List<WeightEntry> weights,
    required List<BodyMeasurement> measurements,
    required List<WorkoutSession> sessions,
    required DateTime now,
    required double currentWeightKg,
  }) {
    final slope = weightSlopeKgPerWeek(entries: weights, now: now);
    final waist = waistChangeCm(measurements: measurements, now: now);
    final strength = strengthTrendPct(sessions: sessions, now: now);

    if (slope == null) {
      return CheckInResult(
        verdict: CheckInVerdict.needMoreData,
        message: 'Log your weight at least twice, 10 or more days apart, '
            'ideally every morning. Then add a waist measurement weekly.',
        waistChangeCm: waist,
        strengthChangePct: strength,
      );
    }

    final pct = slope / math.max(currentWeightKg, 1) * 100;
    CheckInResult result(
      CheckInVerdict v,
      String message, [
      int adjust = 0,
    ]) =>
        CheckInResult(
          verdict: v,
          message: message,
          calorieAdjustment: adjust,
          weightChangePctPerWeek: pct,
          waistChangeCm: waist,
          strengthChangePct: strength,
        );

    final strengthDropping = strength != null && strength <= -5;
    final strengthUp = strength != null && strength >= 2;
    final waistDown = waist != null && waist <= -0.5;
    final waistUp = waist != null && waist >= 1.0;

    switch (goal) {
      case BodyGoal.cut:
        if (pct < -1.0) {
          return result(
            CheckInVerdict.tooFast,
            'You are losing more than 1% of your weight a week. That risks '
            'muscle loss. Add about 150 kcal a day and keep lifting heavy.',
            150,
          );
        }
        if (pct <= -0.25) {
          return result(
            CheckInVerdict.onTrack,
            strengthDropping
                ? 'Weight is falling at a good pace, but your lifts are dropping. Check protein and sleep, and consider +100 kcal.'
                : 'Good pace. Fat is coming off${strength != null ? ' and strength is holding' : ''}. Keep going.',
            strengthDropping ? 100 : 0,
          );
        }
        if (pct <= 0.1) {
          return result(
            CheckInVerdict.stalled,
            'Weight has barely moved in 4 weeks. Trim about 150 kcal a day '
            '(less oil or fried snacks) or add 2,000 steps a day.',
            -150,
          );
        }
        return result(
          CheckInVerdict.wrongDirection,
          'Weight is going up on a cut. Track your food honestly for a week, '
          'then cut about 200 kcal a day.',
          -200,
        );

      case BodyGoal.recomp:
        if (pct < -0.5) {
          return result(
            CheckInVerdict.tooFast,
            'You are losing weight faster than a recomposition needs, which '
            'can cost muscle. Add about 150 kcal a day.',
            150,
          );
        }
        if (pct > 0.3 && !strengthUp) {
          return result(
            CheckInVerdict.wrongDirection,
            'Weight is rising without a matching strength gain. Reduce about 150 kcal a day.',
            -150,
          );
        }
        if (waistDown || strengthUp) {
          return result(
            CheckInVerdict.recompWorking,
            'Weight is steady while ${waistDown ? 'your waist is shrinking' : ''}'
            '${waistDown && strengthUp ? ' and ' : ''}'
            '${strengthUp ? 'your strength is rising' : ''}. '
            'That is exactly what recomposition looks like.',
          );
        }
        if (waistUp) {
          return result(
            CheckInVerdict.wrongDirection,
            'Your waist is growing. Reduce about 150 kcal a day and make sure '
            'steps are above 8,000.',
            -150,
          );
        }
        return result(
          CheckInVerdict.stalled,
          'Nothing is changing yet. Check you are adding reps or weight every '
          'week, hitting your protein, and sleeping well. If it is still flat '
          'in 3 weeks, cut about 100 kcal a day.',
          -100,
        );

      case BodyGoal.leanBulk:
        if (pct > 0.5) {
          return result(
            CheckInVerdict.tooFast,
            'You are gaining faster than muscle can grow, so some of it is '
            'fat. Reduce about 150 kcal a day.',
            -150,
          );
        }
        if (pct >= 0.05) {
          return result(
            waistUp ? CheckInVerdict.tooFast : CheckInVerdict.onTrack,
            waistUp
                ? 'Weight gain is fine but the waist is growing. Trim about 100 kcal a day.'
                : 'Slow, steady gain. This is the right pace for lean muscle.',
            waistUp ? -100 : 0,
          );
        }
        if (pct >= -0.1) {
          return result(
            CheckInVerdict.stalled,
            'Weight is flat. Add about 150 kcal a day (a banana and milk, or a '
            'spoon of ghee on rice).',
            150,
          );
        }
        return result(
          CheckInVerdict.wrongDirection,
          'Weight is falling while trying to build. Add about 250 kcal a day.',
          250,
        );
    }
  }
}
