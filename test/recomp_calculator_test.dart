import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/recomp_calculator.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

UserProfile _profile({
  BiologicalSex sex = BiologicalSex.male,
  double h = 172,
  double w = 65,
  int age = 25,
  BodyGoal? goal,
  GoalType type = GoalType.maintain,
}) => UserProfile(
  name: 'T',
  birthYear: DateTime.now().year - age,
  sex: sex,
  heightCm: h,
  weightKg: w,
  activityLevel: ActivityLevel.moderate,
  goalType: type,
  bodyGoal: goal,
);

BodyMeasurement _m(double waist, {double? neck, double? hip, double? bf}) =>
    BodyMeasurement(
      dateKey: '2026-10-01',
      recordedAt: DateTime(2026, 10, 1),
      waistCm: waist,
      neckCm: neck,
      hipCm: hip,
      bodyFatPct: bf,
    );

WeightEntry _w(DateTime d, double kg) => WeightEntry(
  dateKey: d.toIso8601String().substring(0, 10),
  weightKg: kg,
  recordedAt: d,
);

BodyMeasurement _mAt(DateTime d, double waist) => BodyMeasurement(
  dateKey: d.toIso8601String().substring(0, 10),
  recordedAt: d,
  waistCm: waist,
);

WorkoutSession _session(
  DateTime d,
  double kg,
  int reps, {
  String ex = 'bench',
  SetType type = SetType.working,
}) => WorkoutSession(
  id: d.toIso8601String(),
  routineId: 'r',
  routineName: 'Push',
  startedAt: d,
  setLogs: [
    WorkoutSetLog(
      exerciseId: ex,
      setIndex: 0,
      reps: reps,
      weightKg: kg,
      completed: true,
      setType: type,
    ),
  ],
);

void main() {
  final now = DateTime(2026, 10, 29);

  group('assessment (South Asian cut-offs)', () {
    test('normal BMI + big waist = skinny-fat -> recomp', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 65),
        measurement: _m(92),
      );
      expect(a.bmi, lessThan(23));
      expect(a.shape, BodyShape.skinnyFat);
      expect(a.recommendedGoal, BodyGoal.recomp);
    });

    test('normal BMI + small waist = lean -> lean bulk', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 65),
        measurement: _m(76),
      );
      expect(a.shape, BodyShape.lean);
      expect(a.recommendedGoal, BodyGoal.leanBulk);
    });

    test('BMI >= 25 and high waist -> cut', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 90),
        measurement: _m(104),
      );
      expect(a.shape, BodyShape.overfat);
      expect(a.recommendedGoal, BodyGoal.cut);
    });

    test('BMI 23-25 with high waist -> gentle recomp, not a hard cut', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 72),
        measurement: _m(93),
      );
      expect(a.shape, BodyShape.overfat);
      expect(a.recommendedGoal, BodyGoal.recomp);
    });

    test('BMI above 23 with healthy waist = solid build -> recomp', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 74),
        measurement: _m(80),
      );
      expect(a.shape, BodyShape.athletic);
      expect(a.recommendedGoal, BodyGoal.recomp);
    });

    test('underweight never recommends a cut', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 50),
        measurement: _m(70),
      );
      expect(a.shape, BodyShape.underweight);
      expect(a.recommendedGoal, BodyGoal.leanBulk);
    });

    test('no waist data gives no shape and asks for a measurement', () {
      final a = RecompCalculator.assess(profile: _profile(w: 65));
      expect(a.shape, isNull);
      expect(a.headline, contains('waist'));
    });

    test('female uses 80 cm waist cut-off', () {
      final a = RecompCalculator.assess(
        profile: _profile(sex: BiologicalSex.female, w: 52, h: 160),
        measurement: _m(84),
      );
      expect(a.shape, BodyShape.skinnyFat);
    });

    test('high body fat alone flags skinny-fat even with a modest waist', () {
      final a = RecompCalculator.assess(
        profile: _profile(w: 65),
        measurement: _m(84, bf: 27),
      );
      expect(a.shape, BodyShape.skinnyFat);
    });
  });

  group('Navy body-fat estimate', () {
    test('male 180 cm, waist 90, neck 38 is about 20%', () {
      final bf = RecompCalculator.navyBodyFatPct(
        sex: BiologicalSex.male,
        heightCm: 180,
        waistCm: 90,
        neckCm: 38,
      )!;
      expect(bf, inInclusiveRange(19.0, 20.8));
    });

    test('female needs hip measurement', () {
      expect(
        RecompCalculator.navyBodyFatPct(
          sex: BiologicalSex.female,
          heightCm: 165,
          waistCm: 75,
          neckCm: 31,
        ),
        isNull,
      );
      final bf = RecompCalculator.navyBodyFatPct(
        sex: BiologicalSex.female,
        heightCm: 165,
        waistCm: 75,
        neckCm: 31,
        hipCm: 98,
      )!;
      expect(bf, inInclusiveRange(20.0, 36.0));
    });

    test('neck larger than waist is rejected', () {
      expect(
        RecompCalculator.navyBodyFatPct(
          sex: BiologicalSex.male,
          heightCm: 175,
          waistCm: 35,
          neckCm: 40,
        ),
        isNull,
      );
    });

    test('assessment fills lean and fat mass from the estimate', () {
      final a = RecompCalculator.assess(
        profile: _profile(h: 180, w: 80),
        measurement: _m(90, neck: 38),
      );
      expect(a.bodyFatIsEstimate, isTrue);
      expect(a.fatMassKg! + a.leanMassKg!, closeTo(80, 0.01));
    });
  });

  test('latestMerged keeps the newest value of every field', () {
    final merged = RecompCalculator.latestMerged([
      BodyMeasurement(
        dateKey: '2026-10-01',
        recordedAt: DateTime(2026, 10, 1),
        waistCm: 92,
        neckCm: 37,
      ),
      BodyMeasurement(
        dateKey: '2026-10-20',
        recordedAt: DateTime(2026, 10, 20),
        waistCm: 90,
      ),
    ])!;
    expect(merged.waistCm, 90);
    expect(merged.neckCm, 37);
    expect(RecompCalculator.latestMerged(const []), isNull);
  });

  group('weekly reminder and nearest readings', () {
    test('next Sunday 9:00 from a Wednesday', () {
      final next = RecompCalculator.nextWeeklyOccurrence(
        DateTime(2026, 10, 21, 15),
        weekday: DateTime.sunday,
        hour: 9,
      );
      expect(next, DateTime(2026, 10, 25, 9));
    });

    test(
      'same weekday before the hour fires today, after it fires next week',
      () {
        expect(
          RecompCalculator.nextWeeklyOccurrence(
            DateTime(2026, 10, 25, 8),
            weekday: DateTime.sunday,
            hour: 9,
          ),
          DateTime(2026, 10, 25, 9),
        );
        expect(
          RecompCalculator.nextWeeklyOccurrence(
            DateTime(2026, 10, 25, 9),
            weekday: DateTime.sunday,
            hour: 9,
          ),
          DateTime(2026, 11, 1, 9),
        );
      },
    );

    test('rolls over month and year ends', () {
      final next = RecompCalculator.nextWeeklyOccurrence(
        DateTime(2026, 12, 30, 12),
        weekday: DateTime.sunday,
        hour: 9,
      );
      expect(next, DateTime(2027, 1, 3, 9));
      expect(next.weekday, DateTime.sunday);
    });

    test('weightNear and waistNear pick the closest reading within range', () {
      final ws = [
        _w(DateTime(2026, 10, 1), 70),
        _w(DateTime(2026, 10, 10), 69),
        _w(DateTime(2026, 10, 20), 68),
      ];
      expect(
        RecompCalculator.weightNear(ws, DateTime(2026, 10, 12))!.weightKg,
        69,
      );
      expect(RecompCalculator.weightNear(ws, DateTime(2026, 11, 20)), isNull);

      final ms = [
        _mAt(DateTime(2026, 10, 1), 92),
        _mAt(DateTime(2026, 10, 20), 90),
      ];
      expect(RecompCalculator.waistNear(ms, DateTime(2026, 10, 19)), 90);
      expect(RecompCalculator.waistNear(ms, DateTime(2026, 12, 1)), isNull);
    });
  });

  group('plan consistency', () {
    test('applyGoalToProfile maps goals to the calorie engine', () {
      final cut = RecompCalculator.applyGoalToProfile(
        _profile(w: 90),
        BodyGoal.cut,
      );
      expect(cut.goalType, GoalType.fatLoss);
      expect(cut.goalPace, GoalPace.moderate);
      expect(cut.bodyGoal, BodyGoal.cut);

      final recomp = RecompCalculator.applyGoalToProfile(
        _profile(w: 65, type: GoalType.lose),
        BodyGoal.recomp,
      );
      expect(recomp.goalType, GoalType.maintain);

      final bulk = RecompCalculator.applyGoalToProfile(
        _profile(w: 60),
        BodyGoal.leanBulk,
      );
      expect(bulk.goalType, GoalType.gain);
      expect(bulk.goalPace, GoalPace.mild);
    });

    test('recomp calories equal maintenance, cut stays inside safety caps', () {
      final base = _profile(w: 65);
      final recomp = HealthCalculators.buildNutritionPlan(
        RecompCalculator.applyGoalToProfile(base, BodyGoal.recomp),
      );
      expect(recomp.targetCalories, closeTo(recomp.tdee, 0.5));

      final cutPlan = HealthCalculators.buildNutritionPlan(
        RecompCalculator.applyGoalToProfile(_profile(w: 90), BodyGoal.cut),
      );
      expect(cutPlan.targetCalories, lessThan(cutPlan.tdee));
      expect(cutPlan.targetCalories, greaterThanOrEqualTo(cutPlan.tdee * 0.75));
    });

    test('body goal raises protein above the plain maintenance target', () {
      final plain = HealthCalculators.calculateProteinPlan(_profile(w: 65));
      final recomp = HealthCalculators.calculateProteinPlan(
        _profile(w: 65, goal: BodyGoal.recomp),
      );
      expect(recomp.targetGrams, greaterThan(plain.targetGrams));
      expect(recomp.targetGrams, closeTo(65 * 2.0, 1));
      expect(recomp.reason, contains('Recomposition'));
    });

    test('under 18 ignores the body goal (maintain-only guard)', () {
      final teen = _profile(age: 16, w: 60, goal: BodyGoal.cut);
      final protein = HealthCalculators.calculateProteinPlan(teen);
      expect(protein.factorUsed, lessThan(1.8));
      final plan = HealthCalculators.buildNutritionPlan(teen);
      expect(plan.targetCalories, closeTo(plan.tdee, 0.5));
    });

    test('protein stays within 45% of calories', () {
      final p = _profile(
        w: 120,
        h: 165,
        goal: BodyGoal.cut,
        type: GoalType.lose,
      );
      final plan = HealthCalculators.buildNutritionPlan(p);
      expect(
        plan.proteinGrams * 4,
        lessThanOrEqualTo(plan.targetCalories * 0.45 + 1),
      );
    });
  });

  group('trends', () {
    test('strength trend compares older vs newer half and skips warm-ups', () {
      final sessions = [
        _session(DateTime(2026, 10, 5), 40, 10), // older: e1rm 53.3
        _session(
          DateTime(2026, 10, 7),
          100,
          10,
          type: SetType.warmup,
        ), // ignored
        _session(DateTime(2026, 10, 25), 44, 10), // newer: +10%
      ];
      final t = RecompCalculator.strengthTrendPct(
        sessions: sessions,
        now: now,
      )!;
      expect(t, closeTo(10, 0.1));
    });

    test('strength trend is null when no lift is in both halves', () {
      final sessions = [
        _session(DateTime(2026, 10, 5), 40, 10, ex: 'a'),
        _session(DateTime(2026, 10, 25), 44, 10, ex: 'b'),
      ];
      expect(
        RecompCalculator.strengthTrendPct(sessions: sessions, now: now),
        isNull,
      );
    });

    test('weight slope needs enough span and returns kg per week', () {
      final entries = [
        _w(DateTime(2026, 10, 1), 70.0),
        _w(DateTime(2026, 10, 15), 69.0),
        _w(DateTime(2026, 10, 29), 68.0),
      ];
      final slope = RecompCalculator.weightSlopeKgPerWeek(
        entries: entries,
        now: now,
      )!;
      expect(slope, closeTo(-0.5, 0.01));
      expect(
        RecompCalculator.weightSlopeKgPerWeek(
          entries: entries.sublist(1, 2),
          now: now,
        ),
        isNull,
      );
      expect(
        RecompCalculator.weightSlopeKgPerWeek(
          entries: [
            _w(DateTime(2026, 10, 27), 70),
            _w(DateTime(2026, 10, 29), 69),
          ],
          now: now,
        ),
        isNull,
      );
    });

    test('waist change over the window', () {
      final ms = [
        _mAt(DateTime(2026, 10, 1), 92),
        _mAt(DateTime(2026, 10, 28), 90.5),
      ];
      expect(
        RecompCalculator.waistChangeCm(measurements: ms, now: now),
        closeTo(-1.5, 0.001),
      );
    });
  });

  group('weekly check-in', () {
    List<WeightEntry> series(double start, double perWeek) => [
      for (var i = 0; i <= 4; i++)
        _w(
          DateTime(2026, 10, 1).add(Duration(days: i * 7)),
          start + perWeek * i,
        ),
    ];

    CheckInResult run(
      BodyGoal g,
      List<WeightEntry> w, {
      List<BodyMeasurement> m = const [],
      List<WorkoutSession> s = const [],
    }) => RecompCalculator.evaluateCheckIn(
      goal: g,
      weights: w,
      measurements: m,
      sessions: s,
      now: now,
      currentWeightKg: w.last.weightKg,
    );

    test('needs more data with a single weigh-in', () {
      final r = run(BodyGoal.cut, [_w(DateTime(2026, 10, 28), 70)]);
      expect(r.verdict, CheckInVerdict.needMoreData);
    });

    test('cut: good pace, too fast, stalled, wrong way', () {
      expect(
        run(BodyGoal.cut, series(80, -0.5)).verdict,
        CheckInVerdict.onTrack,
      );
      final fast = run(BodyGoal.cut, series(80, -1.2));
      expect(fast.verdict, CheckInVerdict.tooFast);
      expect(fast.calorieAdjustment, greaterThan(0));
      final stalled = run(BodyGoal.cut, series(80, 0));
      expect(stalled.verdict, CheckInVerdict.stalled);
      expect(stalled.calorieAdjustment, lessThan(0));
      expect(
        run(BodyGoal.cut, series(80, 0.4)).verdict,
        CheckInVerdict.wrongDirection,
      );
    });

    test('recomp: steady weight with waist down is working', () {
      final r = run(
        BodyGoal.recomp,
        series(65, 0),
        m: [
          _mAt(DateTime(2026, 10, 1), 90),
          _mAt(DateTime(2026, 10, 28), 88.5),
        ],
      );
      expect(r.verdict, CheckInVerdict.recompWorking);
      expect(r.calorieAdjustment, 0);
    });

    test('recomp: strength up counts as progress even if waist unchanged', () {
      final r = run(
        BodyGoal.recomp,
        series(65, 0),
        s: [
          _session(DateTime(2026, 10, 5), 40, 10),
          _session(DateTime(2026, 10, 25), 44, 10),
        ],
      );
      expect(r.verdict, CheckInVerdict.recompWorking);
    });

    test('recomp: nothing changing is stalled; fast loss is too fast', () {
      expect(
        run(BodyGoal.recomp, series(65, 0)).verdict,
        CheckInVerdict.stalled,
      );
      expect(
        run(BodyGoal.recomp, series(70, -0.6)).verdict,
        CheckInVerdict.tooFast,
      );
    });

    test('lean bulk: right pace, too fast, flat, falling', () {
      expect(
        run(BodyGoal.leanBulk, series(60, 0.15)).verdict,
        CheckInVerdict.onTrack,
      );
      expect(
        run(BodyGoal.leanBulk, series(60, 0.5)).verdict,
        CheckInVerdict.tooFast,
      );
      final flat = run(BodyGoal.leanBulk, series(60, 0));
      expect(flat.verdict, CheckInVerdict.stalled);
      expect(flat.calorieAdjustment, greaterThan(0));
      expect(
        run(BodyGoal.leanBulk, series(60, -0.3)).verdict,
        CheckInVerdict.wrongDirection,
      );
    });
  });

  test('training advice split ids exist in the workout templates', () {
    final ids = WorkoutAnalytics.starterSplitTemplates()
        .map((t) => t.id)
        .toSet();
    for (final g in BodyGoal.values) {
      expect(ids, contains(RecompCalculator.trainingAdvice(g).splitId));
    }
  });
}
