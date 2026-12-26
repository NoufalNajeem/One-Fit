import 'dart:math' as math;

import '../models/fitness_models.dart';
import 'calories_burned.dart';
import 'health_calculators.dart';

/// Calories in and out for one day, and the deficit or surplus they make.
///
/// The model, chosen so nothing is counted twice:
/// * Base burn: the resting burn (BMR, Mifflin-St Jeor at that day's
///   weight) times 1.2. The 1.2 covers digesting food and desk-level daily
///   life; it is the "Sedentary" level, the same baseline most trackers use
///   before adding exercise.
/// * Walking (from steps) and workouts (saved with each finished workout,
///   already net of resting burn) are added on top.
/// * Balance = eaten minus burned. Below zero is a deficit, above a
///   surplus.
///
/// A day with no food logged is not tracked: its balance would look like a
/// huge deficit that never happened, so periods leave it out.
class EnergyDay {
  const EnergyDay({
    required this.day,
    required this.restingKcal,
    required this.baseKcal,
    required this.walkingKcal,
    required this.workoutKcal,
    required this.eatenKcal,
    required this.foodLogged,
    this.dayFraction = 1,
    this.fullBaseKcal,
  });

  final DateTime day;

  /// Resting burn (BMR) counted for this day (so far, for today).
  final double restingKcal;

  /// Base burn (resting x 1.2) counted for this day (so far, for today).
  final double baseKcal;
  final int walkingKcal;
  final int workoutKcal;
  final double eatenKcal;

  /// Any food logged on this day: only then is the balance meaningful.
  final bool foodLogged;

  /// 1 for a finished day; for today, how much of the day has gone.
  final double dayFraction;

  /// The whole day's base burn (same as [baseKcal] for a finished day).
  final double? fullBaseKcal;

  bool get partial => dayFraction < 1;

  /// Everything burned: base plus walking plus workouts.
  double get burnedKcal => baseKcal + walkingKcal + workoutKcal;

  /// Eaten minus burned: negative is a deficit, positive a surplus.
  double get balanceKcal => eatenKcal - burnedKcal;

  /// Today only: the balance at midnight if nothing more is eaten (the
  /// rest of the day's base burn still to come).
  double get endOfDayBalanceKcal =>
      eatenKcal - ((fullBaseKcal ?? baseKcal) + walkingKcal + workoutKcal);

  /// Where a deficit comes from (each positive part adds to the deficit;
  /// a negative food part means eating above the base).
  double get deficitFromFood => baseKcal - eatenKcal;
}

/// A run of days (a week or a month) added up.
class EnergyPeriod {
  const EnergyPeriod({
    required this.start,
    required this.end,
    required this.days,
  });

  /// First and last day shown (the last may be today).
  final DateTime start;
  final DateTime end;

  /// Every day in the period up to today, oldest first.
  final List<EnergyDay> days;

  /// Days with food logged: the only ones added up.
  List<EnergyDay> get tracked => [
    for (final d in days)
      if (d.foodLogged) d,
  ];

  int get trackedDays => tracked.length;

  double _sum(double Function(EnergyDay d) f) =>
      tracked.fold(0.0, (s, d) => s + f(d));

  double get eatenKcal => _sum((d) => d.eatenKcal);
  double get baseKcal => _sum((d) => d.baseKcal);
  double get walkingKcal => _sum((d) => d.walkingKcal.toDouble());
  double get workoutKcal => _sum((d) => d.workoutKcal.toDouble());
  double get burnedKcal => _sum((d) => d.burnedKcal);

  /// Eaten minus burned over the tracked days.
  double get balanceKcal => eatenKcal - burnedKcal;

  /// The average tracked day.
  double get averageBalanceKcal =>
      trackedDays == 0 ? 0 : balanceKcal / trackedDays;

  double get deficitFromFood => baseKcal - eatenKcal;

  /// Body weight the balance is worth, about 7,700 kcal a kilo (negative
  /// is a loss).
  double get kgEquivalent => EnergyBalance.kgFor(balanceKcal);
}

/// Builds [EnergyDay]s and [EnergyPeriod]s from what was logged. Pure, so
/// unit-tested.
abstract final class EnergyBalance {
  /// Base burn multiplier on BMR (Sedentary level).
  static const baseFactor = 1.2;

  /// Roughly the energy in a kilo of body fat.
  static const kcalPerKg = 7700.0;

  static double kgFor(double kcal) => kcal / kcalPerKg;

  /// One day from what was logged. [weights] give that day's weight (the
  /// last weigh-in on or before it; else the profile's). [now] makes today
  /// count only the part of the day gone so far.
  static EnergyDay day({
    required DateTime day,
    required UserProfile profile,
    required int steps,
    required Iterable<FoodLogEntry> foods,
    required Iterable<WorkoutSession> sessions,
    Iterable<WeightEntry> weights = const [],
    DateTime? now,
  }) {
    final date = DateTime(day.year, day.month, day.day);
    final weight = weightOn(date, weights) ?? profile.weightKg;
    final bmr = HealthCalculators.calculateBmr(
      weightKg: weight,
      heightCm: profile.heightCm,
      age: HealthCalculators.clampAge(profile.ageOn(date)),
      sex: profile.sex,
    );
    final fraction = now == null ? 1.0 : dayFractionAt(date, now);
    final burned = BurnedCalories.forDay(
      day: date,
      steps: steps,
      weightKg: weight,
      sessions: sessions,
    );
    final dayFoods = [
      for (final f in foods)
        if (BurnedCalories.isSameDay(f.loggedAt, date)) f,
    ];
    return EnergyDay(
      day: date,
      restingKcal: bmr * fraction,
      baseKcal: bmr * baseFactor * fraction,
      fullBaseKcal: bmr * baseFactor,
      walkingKcal: burned.stepsKcal,
      workoutKcal: burned.workoutKcal,
      eatenKcal: dayFoods.fold(0.0, (s, f) => s + f.calories),
      foodLogged: dayFoods.isNotEmpty,
      dayFraction: fraction,
    );
  }

  /// How much of [day] has gone at [now]: 1 for a past day, 0 for a
  /// future one.
  static double dayFractionAt(DateTime day, DateTime now) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    if (!now.isBefore(end)) return 1;
    if (!now.isAfter(start)) return 0;
    return now.difference(start).inMinutes / end.difference(start).inMinutes;
  }

  /// The last weigh-in on or before [day].
  static double? weightOn(DateTime day, Iterable<WeightEntry> weights) {
    final key = _key(day);
    WeightEntry? best;
    for (final w in weights) {
      if (w.dateKey.compareTo(key) <= 0 &&
          (best == null || w.dateKey.compareTo(best.dateKey) > 0)) {
        best = w;
      }
    }
    return best?.weightKg;
  }

  /// Monday to Sunday holding [day].
  static (DateTime, DateTime) weekOf(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final start = DateTime(d.year, d.month, d.day - (d.weekday - 1));
    return (start, DateTime(start.year, start.month, start.day + 6));
  }

  /// The calendar month holding [day].
  static (DateTime, DateTime) monthOf(DateTime day) =>
      (DateTime(day.year, day.month), DateTime(day.year, day.month + 1, 0));

  /// Each day from [start] to [end], stopping at [today].
  static List<DateTime> daysBetween(
    DateTime start,
    DateTime end,
    DateTime today,
  ) {
    final last = DateTime(today.year, today.month, today.day);
    final stop = end.isAfter(last) ? last : end;
    return [
      for (
        var d = DateTime(start.year, start.month, start.day);
        !d.isAfter(stop);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
  }

  /// The planned daily balance for the goal (from its pace): about -500
  /// for losing 0.5 kg a week, +250 for a lean gain, 0 for maintaining.
  static int plannedDaily(UserProfile profile) {
    final kcal = profile.goalPace.kcalFor(profile.goalType);
    if (profile.goalType.losing) return -kcal;
    if (profile.goalType.gaining) return kcal;
    return 0;
  }

  /// Weight change from the first to the last weigh-in in [start]..[end],
  /// or null with fewer than two.
  static double? weightChange(
    DateTime start,
    DateTime end,
    Iterable<WeightEntry> weights,
  ) {
    final a = _key(start);
    final b = _key(end);
    final inside =
        weights
            .where(
              (w) => w.dateKey.compareTo(a) >= 0 && w.dateKey.compareTo(b) <= 0,
            )
            .toList()
          ..sort((x, y) => x.dateKey.compareTo(y.dateKey));
    if (inside.length < 2) return null;
    return inside.last.weightKg - inside.first.weightKg;
  }

  /// Whether a daily balance goes the way the goal wants: below zero when
  /// losing, above when gaining, within 250 kcal of even when maintaining.
  static bool onTrack(double dailyBalance, int planned) {
    if (planned < 0) return dailyBalance < 0;
    if (planned > 0) return dailyBalance > 0;
    return dailyBalance.abs() <= 250;
  }

  /// Plain words for a balance: "Deficit" or "Surplus" (or "Even").
  static String word(double kcal) => kcal.abs() < 25
      ? 'Even'
      : kcal < 0
      ? 'Deficit'
      : 'Surplus';

  /// "-1,234 kcal" style, rounded, with a sign.
  static String signed(double kcal, String Function(num) format) {
    final r = kcal.round();
    if (r == 0) return '0 kcal';
    return '${r > 0 ? '+' : '-'}${format(r.abs())} kcal';
  }

  /// A nice round top for a balance chart (at least 100).
  static double chartLimit(Iterable<double> values) {
    final m = values.fold(0.0, (s, v) => math.max(s, v.abs()));
    if (m <= 100) return 100;
    final step = m <= 500 ? 100 : (m <= 2000 ? 250 : 500);
    return (m / step).ceil() * step.toDouble();
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
