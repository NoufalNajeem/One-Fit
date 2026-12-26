import 'dart:math' as math;

import '../models/cycle_models.dart';

/// Where today sits in the cycle, and what comes next.
class CycleStatus {
  const CycleStatus({
    required this.day,
    required this.phase,
    required this.cycleLength,
    required this.periodLength,
    required this.lastStart,
    required this.nextStart,
    required this.alertDate,
    required this.windowDays,
    required this.onPeriod,
    required this.periodDay,
    required this.daysLate,
  });

  /// Cycle day (1 = first day of the last period).
  final int day;
  final CyclePhase phase;

  /// Cycle length used for predictions: the setting, or the recent average
  /// for irregular cycles.
  final int cycleLength;
  final int periodLength;
  final DateTime lastStart;

  /// Expected first day of the next period.
  final DateTime nextStart;

  /// [CycleSettings.daysBefore] days before [nextStart], when the heads-up
  /// is sent.
  final DateTime alertDate;

  /// ± days around [nextStart] for irregular cycles (0 for regular).
  final int windowDays;

  /// Today is a period day (logged, or within the period length of an
  /// ongoing period).
  final bool onPeriod;

  /// Which day of the period, when [onPeriod].
  final int periodDay;

  /// Days past the expected start (0 when not late).
  final int daysLate;

  bool get late => daysLate > 0;

  /// Days until the expected start (negative when late).
  int daysUntil(DateTime today) =>
      CycleCalculator.days(CycleCalculator.dateOnly(today), nextStart);
}

/// Cycle maths. Pure, so every case is unit-tested.
abstract final class CycleCalculator {
  /// The luteal phase is about 14 days in most cycles, so ovulation is
  /// about 14 days before the next period.
  static const lutealDays = 14;

  /// Days before the expected period that the heads-up goes out.
  static const alertDaysBefore = 3;

  static DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Whole days from [a] to [b] (calendar days, DST-safe).
  static int days(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static DateTime addDays(DateTime t, int n) =>
      DateTime(t.year, t.month, t.day + n);

  /// Periods in date order, without future starts.
  static List<CyclePeriodRange> _past(
    List<CyclePeriodRange> periods,
    DateTime today,
  ) {
    final t = dateOnly(today);
    return periods.where((p) => !dateOnly(p.start).isAfter(t)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Lengths of the recent full cycles (start to next start), newest last.
  /// Gaps outside 15 to 60 days (a missed log or a duplicate) are left out.
  static List<int> recentCycleLengths(
    List<CyclePeriodRange> periods, {
    int take = 6,
  }) {
    final sorted = [...periods]..sort((a, b) => a.start.compareTo(b.start));
    final out = <int>[];
    for (var i = 1; i < sorted.length; i++) {
      final gap = days(sorted[i - 1].start, sorted[i].start);
      if (gap >= 15 && gap <= 60) out.add(gap);
    }
    return out.length > take ? out.sublist(out.length - take) : out;
  }

  /// The cycle length to predict with: the setting, or for irregular
  /// cycles the average of the last 3 to 6 cycles (when there are 3).
  static int cycleLengthFor(CycleSettings s, List<CyclePeriodRange> periods) {
    if (!s.irregular) return s.cycleLength;
    final recent = recentCycleLengths(periods);
    if (recent.length < 3) return s.cycleLength;
    return (recent.reduce((a, b) => a + b) / recent.length).round().clamp(
      15,
      60,
    );
  }

  /// ± days of uncertainty for irregular cycles: half the spread of recent
  /// cycles, 2 to 7 days.
  static int windowFor(CycleSettings s, List<CyclePeriodRange> periods) {
    if (!s.irregular) return 0;
    final recent = recentCycleLengths(periods);
    if (recent.length < 2) return 3;
    return ((recent.reduce(math.max) - recent.reduce(math.min)) / 2)
        .ceil()
        .clamp(2, 7);
  }

  /// The phase of [day] in a cycle of [cycleLength] with [periodLength].
  static CyclePhase phaseFor(int day, int cycleLength, int periodLength) {
    if (day <= periodLength) return CyclePhase.menstrual;
    final ovulation = math.max(periodLength + 2, cycleLength - lutealDays);
    if (day < ovulation - 1) return CyclePhase.follicular;
    if (day <= ovulation + 1) return CyclePhase.ovulatory;
    return CyclePhase.luteal;
  }

  /// Today's status, or null before the first period is set.
  static CycleStatus? status({
    required CycleSettings settings,
    required List<CyclePeriodRange> periods,
    required DateTime today,
  }) {
    final past = _past(periods, today);
    if (past.isEmpty) return null;
    final t = dateOnly(today);
    final last = past.last;
    final lastStart = dateOnly(last.start);
    final day = days(lastStart, t) + 1;
    final cycleLength = cycleLengthFor(settings, past);
    final periodLength = settings.periodLength;
    final next = addDays(lastStart, cycleLength);
    final end = last.end == null ? null : dateOnly(last.end!);
    final onPeriod = end != null ? !t.isAfter(end) : day <= periodLength;
    final late = math.max(0, days(next, t));
    return CycleStatus(
      day: day,
      // Late: still the end of the last cycle; never a new one by itself.
      phase: onPeriod
          ? CyclePhase.menstrual
          : phaseFor(math.min(day, cycleLength), cycleLength, periodLength),
      cycleLength: cycleLength,
      periodLength: periodLength,
      lastStart: lastStart,
      nextStart: next,
      alertDate: addDays(next, -settings.daysBefore),
      windowDays: windowFor(settings, past),
      onPeriod: onPeriod,
      periodDay: onPeriod ? day : 0,
      daysLate: late,
    );
  }

  /// Days that were (or are) period days, for the calendar.
  static bool isLoggedPeriodDay(
    DateTime date,
    List<CyclePeriodRange> periods,
    int periodLength,
  ) {
    final d = dateOnly(date);
    for (final p in periods) {
      final s = dateOnly(p.start);
      final e = p.end == null ? addDays(s, periodLength - 1) : dateOnly(p.end!);
      if (!d.isBefore(s) && !d.isAfter(e)) return true;
    }
    return false;
  }

  /// Predicted period days in the next [cycles] cycles, from [status].
  static Set<DateTime> predictedDays(CycleStatus status, {int cycles = 3}) {
    final out = <DateTime>{};
    for (var c = 0; c < cycles; c++) {
      final start = addDays(status.nextStart, c * status.cycleLength);
      for (var i = 0; i < status.periodLength; i++) {
        out.add(addDays(start, i));
      }
    }
    return out;
  }

  /// The periods after logging [flow] on [date]:
  /// spotting and none change nothing; flow inside a period, or on the day
  /// after its last day, extends it; flow anywhere else starts a new period
  /// (Day 1). Never shortens or removes a period.
  static List<CyclePeriodRange> applyFlow(
    List<CyclePeriodRange> periods,
    DateTime date,
    FlowLevel flow,
    int periodLength,
  ) {
    if (!flow.isPeriod) return periods;
    final d = dateOnly(date);
    final sorted = [...periods]..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < sorted.length; i++) {
      final p = sorted[i];
      final s = dateOnly(p.start);
      final e = p.end == null ? addDays(s, periodLength - 1) : dateOnly(p.end!);
      if (!d.isBefore(s) && !d.isAfter(e)) {
        return sorted; // Already a period day.
      }
      // Flow the day after it ended (or up to 2 days later): the same period.
      if (d.isAfter(e) && days(e, d) <= 2 && days(s, d) < 10) {
        sorted[i] = p.copyWith(end: d);
        return sorted;
      }
      // A day or two before a period's start: it started earlier.
      if (d.isBefore(s) && days(d, s) <= 2) {
        sorted[i] = p.copyWith(start: d);
        return sorted;
      }
    }
    return [...sorted, CyclePeriodRange(start: d)]
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  /// The headline under the ring: countdown, "period day N", late.
  static String headline(CycleStatus s, DateTime today) {
    if (s.onPeriod) return 'Period day ${s.periodDay}';
    final until = s.daysUntil(today);
    if (s.late) {
      return '${s.daysLate} day${s.daysLate == 1 ? '' : 's'} late. Period may start soon';
    }
    if (until == 0) return 'Period expected today';
    if (s.windowDays > 0 && until <= s.windowDays) {
      return 'Period may start soon';
    }
    return 'Period in $until day${until == 1 ? '' : 's'}';
  }

  /// Whether to show "see a doctor" signs: cycles often outside 21 to 35
  /// days, a period over 8 days, or more than a week late.
  static bool worthAskingDoctor(CycleStatus s, List<CyclePeriodRange> periods) {
    if (s.daysLate > 7) return true;
    final recent = recentCycleLengths(periods);
    if (recent.length >= 3 &&
        recent.where((l) => l < 21 || l > 35).length >= 2) {
      return true;
    }
    for (final p in periods) {
      if (p.end != null && days(p.start, p.end!) + 1 > 8) return true;
    }
    return false;
  }
}

/// The training tip for today: gentle when today's log has cramps,
/// fatigue, backache or low energy; otherwise the phase's tip.
String adaptiveTrainingTip(CyclePhaseGuide guide, CycleDailyLog? today) {
  final rough =
      today != null &&
      (today.symptoms.any(
            (s) =>
                s == CycleSymptom.cramps ||
                s == CycleSymptom.fatigue ||
                s == CycleSymptom.backache,
          ) ||
          today.energy == CycleEnergy.low ||
          today.flow == FlowLevel.heavy);
  if (rough) {
    return 'Go gentle today: swap heavy barbell sets for walking, mobility or the Relief hub moves. Back to normal training when you feel better.';
  }
  return guide.training;
}
