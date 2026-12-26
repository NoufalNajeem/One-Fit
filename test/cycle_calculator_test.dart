import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/utils/cycle_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime d(int month, int day, [int year = 2026]) =>
      DateTime(year, month, day);
  CyclePeriodRange p(DateTime start, [DateTime? end]) =>
      CyclePeriodRange(start: start, end: end);

  group('status', () {
    test('no periods: nothing to show yet', () {
      expect(
        CycleCalculator.status(
          settings: const CycleSettings(),
          periods: const [],
          today: d(12, 24),
        ),
        isNull,
      );
    });

    test('a future start is ignored', () {
      expect(
        CycleCalculator.status(
          settings: const CycleSettings(),
          periods: [p(d(12, 30))],
          today: d(12, 24),
        ),
        isNull,
      );
    });

    test('28-day cycle: day, phases, next start and the 3-day alert', () {
      const s = CycleSettings(cycleLength: 28, periodLength: 5);
      CycleStatus at(int day) => CycleCalculator.status(
        settings: s,
        periods: [p(d(12, 1))],
        today: d(12, day),
      )!;
      expect(at(1).day, 1);
      expect(at(1).phase, CyclePhase.menstrual);
      expect(at(1).onPeriod, isTrue);
      expect(at(5).phase, CyclePhase.menstrual);
      expect(at(6).onPeriod, isFalse);
      expect(at(6).phase, CyclePhase.follicular);
      // Ovulation near day 14 (28 - 14): days 13 to 15.
      expect(at(12).phase, CyclePhase.follicular);
      expect(at(13).phase, CyclePhase.ovulatory);
      expect(at(15).phase, CyclePhase.ovulatory);
      expect(at(16).phase, CyclePhase.luteal);
      expect(at(28).phase, CyclePhase.luteal);
      expect(at(10).nextStart, d(12, 29));
      expect(at(10).alertDate, d(12, 26));
      expect(at(10).daysUntil(d(12, 10)), 19);
      expect(at(10).late, isFalse);
    });

    test(
      '21-day and 40-day cycles place ovulation 14 days before the next period',
      () {
        CyclePhase phase(int len, int day) =>
            CycleCalculator.phaseFor(day, len, 5);
        // 21 days: ovulation day 7, so days 6 to 8 (day 6 is after the 5-day period).
        expect(phase(21, 6), CyclePhase.ovulatory);
        expect(phase(21, 8), CyclePhase.ovulatory);
        expect(phase(21, 9), CyclePhase.luteal);
        // 40 days: ovulation day 26.
        expect(phase(40, 24), CyclePhase.follicular);
        expect(phase(40, 26), CyclePhase.ovulatory);
        expect(phase(40, 28), CyclePhase.luteal);
        // Never before the period ends, even for very short cycles.
        expect(CycleCalculator.phaseFor(6, 15, 8), CyclePhase.menstrual);
        expect(CycleCalculator.phaseFor(9, 15, 8), CyclePhase.ovulatory);
      },
    );

    test('late period: stays in the old cycle and counts days late', () {
      const s = CycleSettings(cycleLength: 28);
      final st = CycleCalculator.status(
        settings: s,
        periods: [p(d(11, 20))],
        today: d(12, 21),
      )!;
      expect(st.day, 32);
      expect(st.late, isTrue);
      expect(st.daysLate, 3);
      expect(st.phase, CyclePhase.luteal);
      expect(st.onPeriod, isFalse);
      expect(
        CycleCalculator.headline(st, d(12, 21)),
        '3 days late. Period may start soon',
      );
    });

    test('expected today and countdown headlines', () {
      const s = CycleSettings(cycleLength: 28);
      final today = CycleCalculator.status(
        settings: s,
        periods: [p(d(11, 26))],
        today: d(12, 24),
      )!;
      expect(
        CycleCalculator.headline(today, d(12, 24)),
        'Period expected today',
      );
      final soon = CycleCalculator.status(
        settings: s,
        periods: [p(d(12, 1))],
        today: d(12, 20),
      )!;
      expect(CycleCalculator.headline(soon, d(12, 20)), 'Period in 9 days');
      final on = CycleCalculator.status(
        settings: s,
        periods: [p(d(12, 22))],
        today: d(12, 24),
      )!;
      expect(CycleCalculator.headline(on, d(12, 24)), 'Period day 3');
    });

    test('a logged end ends the period early; an unlogged end uses the period length', () {
      const s = CycleSettings(periodLength: 5);
      final ended = CycleCalculator.status(
        settings: s,
        periods: [p(d(12, 1), d(12, 3))],
        today: d(12, 4),
      )!;
      expect(ended.onPeriod, isFalse);
      final longer = CycleCalculator.status(
        settings: s,
        periods: [p(d(12, 1), d(12, 7))],
        today: d(12, 7),
      )!;
      expect(longer.onPeriod, isTrue);
      expect(longer.periodDay, 7);
    });
  });

  group('irregular cycles', () {
    final history = [
      p(d(7, 1)),
      p(d(8, 5)), // 35
      p(d(9, 4)), // 30
      p(d(10, 10)), // 36
      p(d(11, 8)), // 29
    ];

    test('the average of recent cycles, with a window', () {
      const s = CycleSettings(cycleLength: 28, irregular: true);
      expect(CycleCalculator.recentCycleLengths(history), [35, 30, 36, 29]);
      expect(CycleCalculator.cycleLengthFor(s, history), 33);
      // Spread 29..36 -> ±4 days.
      expect(CycleCalculator.windowFor(s, history), 4);
      final st = CycleCalculator.status(
        settings: s,
        periods: history,
        today: d(12, 1),
      )!;
      expect(st.nextStart, d(12, 11));
      expect(st.windowDays, 4);
      expect(CycleCalculator.headline(st, d(12, 8)), 'Period may start soon');
    });

    test('fewer than 3 cycles: the setting, with a ±3 day window', () {
      const s = CycleSettings(cycleLength: 30, irregular: true);
      final short = history.take(2).toList();
      expect(CycleCalculator.cycleLengthFor(s, short), 30);
      expect(CycleCalculator.windowFor(s, short.take(1).toList()), 3);
    });

    test('regular cycles ignore history and have no window', () {
      const s = CycleSettings(cycleLength: 28);
      expect(CycleCalculator.cycleLengthFor(s, history), 28);
      expect(CycleCalculator.windowFor(s, history), 0);
    });

    test('odd gaps (a missed log or a double entry) are left out', () {
      expect(
        CycleCalculator.recentCycleLengths([
          p(d(1, 1)),
          p(d(1, 5)),
          p(d(4, 5)),
        ]),
        isEmpty,
      );
    });
  });

  group('logging flow', () {
    final periods = [p(d(12, 1))];

    test('spotting never starts a new cycle', () {
      expect(
        CycleCalculator.applyFlow(periods, d(12, 20), FlowLevel.spotting, 5),
        periods,
      );
      expect(
        CycleCalculator.applyFlow(periods, d(12, 20), FlowLevel.none, 5),
        periods,
      );
    });

    test('flow on a new day starts Day 1 of a new period', () {
      final out = CycleCalculator.applyFlow(
        periods,
        d(12, 26),
        FlowLevel.medium,
        5,
      );
      expect(out.length, 2);
      expect(out.last.start, d(12, 26));
      final st = CycleCalculator.status(
        settings: const CycleSettings(),
        periods: out,
        today: d(12, 26),
      )!;
      expect(st.day, 1);
    });

    test('flow inside a period changes nothing; the day after extends it', () {
      expect(
        CycleCalculator.applyFlow(periods, d(12, 3), FlowLevel.heavy, 5),
        periods,
      );
      final out = CycleCalculator.applyFlow(
        periods,
        d(12, 6),
        FlowLevel.light,
        5,
      );
      expect(out.single.end, d(12, 6));
    });

    test('flow a day before a period moves its start earlier', () {
      final out = CycleCalculator.applyFlow(
        periods,
        d(11, 30),
        FlowLevel.light,
        5,
      );
      expect(out.single.start, d(11, 30));
    });

    test('backfilling an old period keeps them in order', () {
      final out = CycleCalculator.applyFlow(
        periods,
        d(10, 30),
        FlowLevel.medium,
        5,
      );
      expect(out.map((e) => e.start), [d(10, 30), d(12, 1)]);
    });
  });

  test('calendar: logged and predicted period days', () {
    const s = CycleSettings(cycleLength: 28, periodLength: 4);
    final periods = [p(d(12, 1))];
    expect(CycleCalculator.isLoggedPeriodDay(d(12, 4), periods, 4), isTrue);
    expect(CycleCalculator.isLoggedPeriodDay(d(12, 5), periods, 4), isFalse);
    final st = CycleCalculator.status(
      settings: s,
      periods: periods,
      today: d(12, 10),
    )!;
    final predicted = CycleCalculator.predictedDays(st, cycles: 2);
    expect(predicted, contains(d(12, 29)));
    expect(predicted, contains(d(1, 1, 2027)));
    expect(predicted, contains(d(1, 26, 2027)));
    expect(predicted.length, 8);
  });

  test('when to suggest seeing a doctor', () {
    const s = CycleSettings();
    final late = CycleCalculator.status(
      settings: s,
      periods: [p(d(11, 1))],
      today: d(12, 10),
    )!;
    expect(CycleCalculator.worthAskingDoctor(late, [p(d(11, 1))]), isTrue);
    final fine = CycleCalculator.status(
      settings: s,
      periods: [p(d(12, 1))],
      today: d(12, 10),
    )!;
    expect(CycleCalculator.worthAskingDoctor(fine, [p(d(12, 1))]), isFalse);
    expect(
      CycleCalculator.worthAskingDoctor(fine, [p(d(12, 1), d(12, 10))]),
      isTrue,
    );
  });

  test('settings stay within 21-40 and 2-8 days, and round-trip', () {
    const s = CycleSettings();
    expect(s.copyWith(cycleLength: 60).cycleLength, 40);
    expect(s.copyWith(cycleLength: 10).cycleLength, 21);
    expect(s.copyWith(periodLength: 12).periodLength, 8);
    final back = CycleSettings.fromMap(
      s.copyWith(enabled: true, irregular: true).toMap(),
    );
    expect(back.enabled, isTrue);
    expect(back.irregular, isTrue);
    expect(back.discreet, isTrue);
    final log = CycleDailyLog(
      dateKey: '2026-12-24',
      flow: FlowLevel.spotting,
      symptoms: const {CycleSymptom.cramps, CycleSymptom.fatigue},
      mood: CycleMood.calm,
      note: 'ok',
    );
    final again = CycleDailyLog.fromMap(log.toMap());
    expect(again.flow, FlowLevel.spotting);
    expect(again.symptoms, {CycleSymptom.cramps, CycleSymptom.fatigue});
    expect(again.mood, CycleMood.calm);
  });
}
