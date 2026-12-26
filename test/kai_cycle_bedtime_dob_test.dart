import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/coach_hello.dart';
import 'package:fit_one/core/utils/coach_wellbeing.dart';
import 'package:fit_one/core/utils/cycle_calculator.dart';
import 'package:fit_one/core/widgets/birth_date_field.dart';
import 'package:fit_one/features/onboarding/onboarding_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late CycleRelief relief;
  // Thursday 24 Dec 2026, 1 PM.
  final now = DateTime(2026, 12, 24, 13);

  setUpAll(() {
    relief = CycleRelief.fromMap(
      jsonDecode(File('assets/data/cycle_relief.json').readAsStringSync())
          as Map,
    );
  });

  CoachData data({
    bool female = true,
    CycleSettings? settings,
    List<CyclePeriodRange> periods = const [],
    CycleDailyLog? todayLog,
    DateTime? at,
  }) {
    final when = at ?? now;
    final s = settings ?? const CycleSettings();
    return CoachData(
      name: 'Anu',
      now: when,
      goal: GoalType.maintain,
      kcalTarget: 1900,
      proteinTarget: 90,
      carbsTarget: 220,
      fatTarget: 60,
      kcalEaten: 800,
      proteinEaten: 40,
      carbsEaten: 100,
      fatEaten: 25,
      foodLogs: const [],
      waterMl: 1000,
      waterGoalMl: 2500,
      steps: 4000,
      stepGoal: 8000,
      stepSource: 'phone',
      activeMinutes: 20,
      burnedKcal: 150,
      female: female,
      cycleSettings: s,
      cycle: CycleCalculator.status(settings: s, periods: periods, today: when),
      cyclePeriods: periods,
      cycleToday: todayLog,
      cycleRelief: relief,
    );
  }

  // Tracking on; last period started [daysAgo] days before 24 Dec.
  CoachData tracking(int daysAgo, {int length = 28, CycleDailyLog? log}) {
    final start = DateTime(2026, 12, 24 - daysAgo);
    return data(
      settings: CycleSettings(enabled: true, cycleLength: length),
      periods: [
        CyclePeriodRange(
          start: DateTime(start.year, start.month, start.day - length),
          end: DateTime(start.year, start.month, start.day - length + 4),
        ),
        CyclePeriodRange(start: start),
      ],
      todayLog: log,
    );
  }

  CoachReply ask(String q, CoachData d) => CoachEngine.answer(q, d);

  group('Kai: periods', () {
    test('next period: date, days to go, phase and an open action', () {
      final r = ask('When is my next period?', tracking(10));
      // Started 14 Dec; 28 days later is 11 Jan.
      expect(r.text, contains('Mon 11 Jan'));
      expect(r.text, contains('in 18 days'));
      expect(r.text, contains('follicular'));
      expect(r.title, 'Period in 18 days');
      expect(r.actions.single.kind, CoachActionKind.openCycle);
      expect(r.stats.map((s) => s.label), contains('Cycle day'));
    });

    test('typos and Manglish still reach period answers', () {
      for (final q in [
        'when is my next peroid',
        'next preiod date',
        'masamura eppol varum',
        'next menses',
      ]) {
        expect(ask(q, tracking(10)).title, 'Period in 18 days', reason: q);
      }
    });

    test('on a period: day N and gentle advice', () {
      final r = ask('when will my period come', tracking(1));
      expect(r.title, 'Period day 2');
      expect(r.text, contains('day 2 of your period'));
    });

    test('late: days late, causes, never auto-starts', () {
      final r = ask('Is my period late?', tracking(31));
      expect(r.title, '3 days late');
      expect(r.text, contains('Stress'));
      expect(r.text, contains('pregnant'));
      final not = ask('Is my period late?', tracking(10));
      expect(not.title, 'Not late');
    });

    test('phase and cycle day, with the training and food guide', () {
      final r = ask('Which cycle phase am I in?', tracking(20));
      expect(r.title, 'Luteal phase');
      expect(r.text, contains('Cycle day 21'));
      expect(r.text, contains('Training:'));
      expect(r.text, contains('Food:'));
    });

    test('cramps relief uses the relief guide and today\'s symptoms', () {
      final r = ask(
        'period cramps relief',
        tracking(
          1,
          log: CycleDailyLog(
            dateKey: FitStorage.dateKey(now),
            flow: FlowLevel.heavy,
            symptoms: const {CycleSymptom.cramps},
          ),
        ),
      );
      expect(r.title, 'Period pain relief');
      expect(r.text, contains('You logged cramps today'));
      expect(r.text, contains('Warm compress'));
      expect(r.actions.single.kind, CoachActionKind.openReliefHub);
    });

    test('"cramps" alone is periods only when tracking; legs never', () {
      expect(ask('cramps', tracking(1)).title, 'Period pain relief');
      expect(CoachCycle.isAbout('cramps', data()), isFalse);
      expect(
        CoachCycle.isAbout('leg cramps after running', tracking(1)),
        isFalse,
      );
      expect(
        CoachCycle.isAbout('how long rest period between sets', tracking(1)),
        isFalse,
      );
    });

    test('food and exercise on a period', () {
      final food = ask('What should I eat during periods?', tracking(1));
      expect(food.title, 'Food for your period');
      expect(food.text, contains('ginger'));
      final move = ask('Can I workout on my period?', tracking(1));
      expect(move.title, 'Exercise on your period');
      expect(move.text, contains('Yes, you can train'));
      expect(move.text, contains("Child's pose"));
    });

    test('ovulation estimate with a clear caveat', () {
      final r = ask('when do I ovulate', tracking(10));
      // 14 days before 11 Jan.
      expect(r.text, contains('Mon 28 Dec'));
      expect(r.text, contains('birth control'));
    });

    test('irregular / PCOS, history, doctor', () {
      expect(
        ask('I have PCOS, irregular periods', tracking(10)).title,
        'Irregular cycles and PCOS',
      );
      final h = ask('how long is my cycle', tracking(10));
      expect(h.title, 'Your cycle');
      expect(h.text, contains('Last period started Mon 14 Dec'));
      final doc = ask('when to see a doctor about periods', tracking(10));
      expect(doc.title, 'When to see a doctor');
      expect(doc.text, contains('heavy bleeding'));
    });

    test('reminders: dates, 9 AM, discreet wording', () {
      final r = ask('period reminders', tracking(10));
      expect(r.title, 'Period reminders');
      expect(r.text, contains('3 days before: on (Fri 8 Jan, 9 AM)'));
      expect(r.text, contains('Fit One check-in'));
    });

    test('logging: tells how, opens the tracker', () {
      final r = ask('my period started today', tracking(10));
      expect(r.title, 'Log your period');
      expect(r.text, contains('Spotting'));
      expect(ask('my period ended', tracking(2)).title, 'Period ended');
    });

    test('not set up: offers setup instead of guessing', () {
      final r = ask('when is my next period', data());
      expect(r.title, 'Cycle tracking');
      expect(r.text, contains('Turn on cycle tracking'));
      expect(r.actions.single.label, 'Set up cycle tracking');
      // General advice still works without tracking.
      expect(ask('period pain relief', data()).title, 'Period pain relief');
    });

    test('Kai lists periods in what it can do', () {
      expect(ask('what can you do', data()).text, contains('Periods:'));
    });
  });

  group('Kai bubble: cycle lines', () {
    final today = DateTime(2026, 12, 24);
    CycleStatus statusFor(int daysAgo) => CycleCalculator.status(
      settings: const CycleSettings(enabled: true),
      periods: [CyclePeriodRange(start: DateTime(2026, 12, 24 - daysAgo))],
      today: today,
    )!;

    test('offer for women only, until Not now', () {
      expect(
        CoachCycle.tip(
          female: true,
          settings: const CycleSettings(),
          status: null,
          today: today,
        )?.text,
        contains('Track your cycle?'),
      );
      expect(
        CoachCycle.tip(
          female: false,
          settings: const CycleSettings(),
          status: null,
          today: today,
        ),
        isNull,
      );
      expect(
        CoachCycle.tip(
          female: true,
          settings: const CycleSettings(promptDismissed: true),
          status: null,
          today: today,
        ),
        isNull,
      );
    });

    test('period day, due soon, due today, late', () {
      const on = CycleSettings(enabled: true);
      String line(int daysAgo) => CoachCycle.tip(
        female: true,
        settings: on,
        status: statusFor(daysAgo),
        today: today,
      )!.text;
      expect(line(0), startsWith('Period day 1'));
      expect(line(26), startsWith('Period in 2 days'));
      expect(line(28), startsWith('Period expected today'));
      expect(line(30), startsWith('Period 2 days late'));
      expect(line(10), startsWith('Cycle day 11, follicular'));
    });

    test('CoachHello puts the cycle line in the round for women', () {
      final tips = CoachHello.tips(
        name: 'Anu',
        hour: 13,
        kcalLeft: 500,
        proteinLeft: 30,
        anyFoodLogged: true,
        waterMl: 500,
        waterGoalMl: 2500,
        steps: 2000,
        stepGoal: 8000,
        female: true,
        cycleSettings: const CycleSettings(enabled: true),
        cycle: statusFor(26),
        today: today,
      );
      expect(tips.map((t) => t.text), contains(startsWith('Period in 2 days')));
    });
  });

  group('Bedtime', () {
    List<CoachTip> tipsAt(int hour, {int day = 0}) => CoachHello.tips(
      name: 'Anu Mathew',
      hour: hour,
      kcalLeft: 500,
      proteinLeft: 30,
      anyFoodLogged: true,
      waterMl: 500,
      waterGoalMl: 2500,
      steps: 2000,
      stepGoal: 8000,
      day: day,
    );

    test('from 11 PM Kai only says good night', () {
      for (final h in [23, 0, 2]) {
        final tips = tipsAt(h);
        expect(tips.first.text, 'Time to sleep, Anu 😴 GN!');
        expect(tips.any((t) => t.text.contains('kcal')), isFalse);
        expect(tips.any((t) => t.text.contains('water')), isFalse);
      }
      // The order rotates day to day.
      expect(tipsAt(23, day: 1).first.text, isNot(tipsAt(23).first.text));
    });

    test('10 PM: a wind-down line joins the round; daytime has none', () {
      expect(tipsAt(22).map((t) => t.text), contains(startsWith('Wind down')));
      expect(
        tipsAt(13)
            .any((t) => t.text.contains('sleep') || t.text.contains('GN')),
        isFalse,
      );
    });

    test('the reminder is at 11 PM: tonight, or tomorrow when past', () {
      expect(
        CoachBedtime.nextAt(DateTime(2026, 12, 24, 22, 59)),
        DateTime(2026, 12, 24, 23),
      );
      expect(
        CoachBedtime.nextAt(DateTime(2026, 12, 24, 23, 0)),
        DateTime(2026, 12, 25, 23),
      );
      expect(
        CoachBedtime.nextAt(DateTime(2026, 12, 31, 23, 30)),
        DateTime(2027, 1, 1, 23),
      );
      expect(CoachBedtime.notification(0).title, 'Time to sleep 😴');
      expect(
        CoachBedtime.notification(1).body,
        isNot(CoachBedtime.notification(0).body),
      );
    });

    test('Kai answers bedtime questions and says good night', () {
      final r = ask('what time should I sleep?', data());
      expect(r.title, 'Bedtime');
      expect(r.text, contains('11 PM'));
      final late = ask(
        'sleep reminder',
        data(at: DateTime(2026, 12, 24, 23, 40)),
      );
      expect(late.text, startsWith('Right now'));
      expect(ask('good night', data()).text, startsWith('Good night'));
    });
  });

  group('Date of birth', () {
    final dob = DateTime(1996, 3, 12);
    final p = UserProfile.initial().copyWith(birthDate: dob);

    test('exact age turns over on the birthday', () {
      expect(p.birthYear, 1996);
      expect(p.ageOn(DateTime(2026, 3, 11)), 29);
      expect(p.ageOn(DateTime(2026, 3, 12)), 30);
      // Old profiles without a date keep the year-based age.
      final old = UserProfile.initial().copyWith(birthYear: 1996);
      expect(old.birthDate, isNull);
      expect(old.ageOn(DateTime(2026, 1, 1)), 30);
    });

    test('saved and read back as a date; legacy maps still load', () {
      final map = p.toMap();
      expect(map['birthDate'], '1996-03-12');
      expect(UserProfile.fromMap(map).birthDate, dob);
      final legacy = Map.of(map)..remove('birthDate');
      final back = UserProfile.fromMap(legacy);
      expect(back.birthDate, isNull);
      expect(back.birthYear, 1996);
    });

    test('limits: 13 to 100 years back; 29 Feb falls on 28 Feb', () {
      final l = birthDateLimits(DateTime(2028, 2, 29, 15));
      expect(l.last, DateTime(2015, 2, 28));
      expect(l.first, DateTime(1928, 2, 29));
      expect(l.suggested, DateTime(2003, 1, 1));
    });
  });

  group('Onboarding asks the date of birth', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });
    setUp(FitStorage.resetForTests);

    testWidgets('after the name, before height; Next waits for it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 1400),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const OnboardingScreen(),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      final name = tester.getTopLeft(find.text('First name')).dy;
      final birth = tester.getTopLeft(find.text('Date of birth')).dy;
      final height = tester.getTopLeft(find.text('Height')).dy;
      expect(name < birth && birth < height, isTrue);
      expect(find.text('Birth year'), findsNothing);

      FilledButton next() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Next'),
      );
      expect(next().onPressed, isNull);

      await tester.tap(find.byType(BirthDateField));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '03/12/1996');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.textContaining('12 Mar 1996'), findsOneWidget);
      expect(next().onPressed, isNotNull);
    });
  });

  group('Kai on the Cycle tab', () {
    List<CoachTip> cycleTips({CycleStatus? status, int day = 0}) =>
        CoachHello.tips(
          name: 'Anu',
          hour: 13,
          kcalLeft: 900,
          proteinLeft: 40,
          anyFoodLogged: true,
          waterMl: 500,
          waterGoalMl: 2100,
          steps: 1500,
          stepGoal: 8000,
          todayPlan: 'Push',
          day: day,
          female: true,
          cycleSettings: const CycleSettings(enabled: true),
          cycle: status,
          today: now,
          page: CoachPage.cycle,
        );

    test('only period topics, nothing about food, steps or workouts', () {
      final all = [
        for (var d = 0; d < 7; d++) ...cycleTips(day: d),
        for (final p in CyclePhase.values) ...CoachHello.phaseTips(p),
      ];
      for (final t in all) {
        expect(t.text, isNot(matches(RegExp(r'kcal|steps|water|Push day'))));
      }
      // Every tap asks Kai a question it answers as a period question.
      for (final t in all.where((t) => t.ask != null)) {
        final q = t.ask!.toLowerCase();
        expect(CoachCycle.isAbout(q, tracking(10)), isTrue, reason: t.ask);
        expect(CoachCycle.answer(q, tracking(10)), isNotNull, reason: t.ask);
      }
    });

    test('a tip for each phase, first after the cycle line', () {
      for (final p in CyclePhase.values) {
        expect(CoachHello.phaseTips(p), isNotEmpty, reason: p.label);
      }
      expect(CoachHello.phaseTips(null), isEmpty);
    });
  });
}
