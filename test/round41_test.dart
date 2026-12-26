import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/auth_service.dart';
import 'package:fit_one/core/services/cloud_sync_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_hello.dart';
import 'package:fit_one/core/utils/coach_wellbeing.dart';
import 'package:fit_one/core/utils/cycle_calculator.dart';
import 'package:fit_one/core/utils/cycle_reminders.dart';
import 'package:fit_one/features/auth/auth_screen.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:fit_one/features/cycle/relief_hub_screen.dart';
import 'package:fit_one/features/cycle/today_cycle_card.dart';
import 'package:fit_one/features/profile/settings_cards.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:fit_one/features/onboarding/onboarding_screen.dart';
import 'package:fit_one/features/workouts/move_guide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/onboarding_helper.dart';

/// Round 41: smooth full-width move demos, warm-up header, Kai on every
/// page, the Cycle tab, cycle reminder options, email codes and the daily
/// backup.
void main() {
  late CycleRelief relief;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    relief = CycleRelief.fromMap(
      jsonDecode(File('assets/data/cycle_relief.json').readAsStringSync())
          as Map,
    );
  });

  setUp(() async {
    await FitStorage.resetForTests();
    await FitStorage.saveProfile(
      UserProfile.initial().copyWith(
        name: 'Anu',
        sex: BiologicalSex.female,
        onboardingComplete: true,
      ),
    );
    await FitStorage.savePermissionsPrompted();
  });

  List<Exercise> library() => (jsonDecode(
    File('assets/data/exercises.json').readAsStringSync(),
  ) as List).whereType<Map>().map(Exercise.fromMap).toList();

  /// Pumps frames and lets real async work (assets, Hive) finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    double w = 390,
    double h = 1400,
  }) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: Size(w, h), disableAnimations: true),
        child: ProviderScope(
          overrides: [cycleReliefProvider.overrideWith((ref) async => relief)],
          child: MaterialApp(theme: AppTheme.light(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await settle(tester);
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  group('move demos', () {
    test('almost every move has two matching photos to play', () {
      final all = library();
      final two = all.where((e) => e.imageAssetPaths.length == 2).toList();
      expect(two.length, greaterThanOrEqualTo(880));
      for (final e in all) {
        for (final p in e.imageAssetPaths) {
          expect(File(p).existsSync(), isTrue, reason: '${e.name}: $p');
        }
      }
      final rolls = all.firstWhere((e) => e.id == 'wu_shoulder_rolls');
      expect(rolls.imageAssetPaths, hasLength(2));
    });

    test(
      'the box keeps a landscape photo\'s shape; portrait gets a square',
      () {
        expect(MotionDemo.boxAspect(1.5), 1.5);
        expect(MotionDemo.boxAspect(850 / 567), closeTo(1.5, 0.01));
        expect(MotionDemo.boxAspect(280 / 420), 1.0);
        expect(MotionDemo.boxAspect(null), 1.5);
        expect(MotionDemo.boxAspect(3.0), 2.0);
      },
    );

    test('slow: each position held 2 s with a gentle fade', () {
      expect(MotionDemo.frameTime, const Duration(seconds: 2));
      expect(MotionDemo.fadeTime.inMilliseconds, greaterThanOrEqualTo(500));
    });

    testWidgets('fills the card width; both photos stay loaded', (
      tester,
    ) async {
      const paths = [
        'assets/exercises/cd_chest_stretch_0.webp',
        'assets/exercises/cd_chest_stretch_1.webp',
      ];
      await pump(
        tester,
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: Column(children: [MotionDemo(paths: paths)]),
          ),
        ),
      );
      final box = tester.getSize(find.byType(ClipRRect).first);
      expect(box.width, 390 - 48);
      expect(box.height, closeTo((390 - 48) / 1.5, 1));
      // Start and end photos are both in the tree: no reload, no flicker.
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.byType(AnimatedOpacity), findsOneWidget);
    });
  });

  group('Kai on every page', () {
    List<CoachTip> tips(CoachPage page, {int hour = 13}) => CoachHello.tips(
      name: 'Anu',
      hour: hour,
      kcalLeft: 900,
      proteinLeft: 40,
      anyFoodLogged: true,
      waterMl: 500,
      waterGoalMl: 2100,
      steps: 1500,
      stepGoal: 8000,
      todayPlan: 'Push',
      page: page,
    );

    test('each page talks about that page', () {
      final food = tips(CoachPage.nutrition).map((t) => t.text).join('|');
      expect(food, contains('kcal left'));
      expect(food, contains('glass of water'));
      expect(food, isNot(contains('steps')));
      expect(food, isNot(contains("I'm Kai")));
      final gym = tips(CoachPage.workouts).map((t) => t.text).join('|');
      expect(gym, contains('steps'));
      expect(gym, contains('Push day'));
      expect(gym, isNot(contains('kcal left')));
      final cycle = tips(CoachPage.cycle).map((t) => t.text).join('|');
      expect(cycle, anyOf(contains('Cramps'), contains('period')));
      final me = tips(CoachPage.profile).map((t) => t.text).join('|');
      expect(me, anyOf(contains('weight'), contains('goal'), contains('BMI')));
      // Today keeps everything, greeting first.
      final today = tips(CoachPage.today);
      expect(today.first.text, contains("I'm Kai"));
      expect(today.length, greaterThan(tips(CoachPage.nutrition).length));
    });

    test('late at night every page only says good night', () {
      for (final p in CoachPage.values) {
        final t = tips(p, hour: 23);
        expect(
          t.first.text.toLowerCase(),
          anyOf(contains('sleep'), contains('gn')),
        );
        expect(t.any((x) => x.text.contains('kcal')), isFalse);
      }
    });

    test('pick: first line first, then round the rest', () {
      const t = [CoachTip('a'), CoachTip('b'), CoachTip('c')];
      expect(CoachButton.pick(t, 0).text, 'a');
      expect(CoachButton.pick(t, 1).text, 'b');
      expect(CoachButton.pick(t, 2).text, 'c');
      expect(CoachButton.pick(t, 3).text, 'b');
      expect(CoachButton.pick(const [CoachTip('x')], 5).text, 'x');
      expect(CoachButton.pick(const [], 0).text, '');
    });

    testWidgets('the bubble sits left of the robot, like Today', (
      tester,
    ) async {
      kaiAutoTalk = true;
      CoachButton.resetHello();
      addTearDown(() {
        kaiAutoTalk = false;
        CoachButton.resetHello();
      });
      await pump(
        tester,
        Scaffold(
          appBar: AppBar(
            title: const Text('Nutrition'),
            actions: const [
              CoachButton(page: CoachPage.nutrition),
              SizedBox(width: 16),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      final robot = tester.getRect(find.byTooltip('Ask Kai'));
      Finder bubbleText() => find.byWidgetPredicate(
        (w) => w is Text && w.maxLines == 2 && w.data != 'Nutrition',
      );
      final bubble = bubbleText();
      expect(bubble, findsOneWidget);
      final r = tester.getRect(bubble);
      expect(r.right, lessThan(robot.left));
      expect((r.center.dy - robot.center.dy).abs(), lessThan(14));
      // Goes away by itself, then speaks again while the page is open.
      await tester.pump(CoachButton.showFor);
      await tester.pump(const Duration(milliseconds: 400));
      expect(bubbleText(), findsNothing);
      // About 7.8 s have passed: land just after the 40 s repeat.
      await tester.pump(CoachButton.repeatEvery - const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(bubbleText(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Cycle tab', () {
    test('after Nutrition, only when shown', () {
      expect(AppTab.visible(showCycle: false), [0, 1, 2, 3]);
      expect(AppTab.visible(showCycle: true), [
        AppTab.today,
        AppTab.nutrition,
        AppTab.cycle,
        AppTab.workouts,
        AppTab.profile,
      ]);
    });

    Finder navLabel(String s) =>
        find.descendant(of: find.byType(NavigationBar), matching: find.text(s));

    testWidgets(
      'women with tracking on get it; turning tracking off hides it',
      (tester) async {
        // The one-time switch-on for existing users already ran.
        await tester.runAsync(FitStorage.saveCycleAutoOnDone);
        final c = await pump(tester, const AppShell(), w: 400, h: 860);
        expect(navLabel('Cycle'), findsNothing);
        await tester.runAsync(
          () => c
              .read(cycleProvider.notifier)
              .updateSettings(const CycleSettings(enabled: true)),
        );
        await tester.pump();
        expect(navLabel('Cycle'), findsOneWidget);
        // In order: Today, Nutrition, Cycle, Workouts, Profile.
        final xs = [
          for (final l in [
            'Today',
            'Nutrition',
            'Cycle',
            'Workouts',
            'Profile',
          ])
            tester.getCenter(navLabel(l)).dx,
        ];
        expect(xs, orderedEquals([...xs]..sort()));
        await tester.tap(navLabel('Cycle'));
        await settle(tester);
        expect(c.read(navTabProvider), AppTab.cycle);
        expect(find.text('Menstrual cycle'), findsOneWidget);
        // Tracking off: the tab goes, and the app falls back to Today.
        await tester.runAsync(
          () => c.read(cycleProvider.notifier).setEnabled(false),
        );
        await settle(tester);
        expect(navLabel('Cycle'), findsNothing);
        expect(find.text('Menstrual cycle'), findsNothing);
      },
    );

    testWidgets('never for men, even with tracking on', (tester) async {
      await tester.runAsync(
        () => FitStorage.saveProfile(
          UserProfile.initial().copyWith(
            name: 'Arun',
            sex: BiologicalSex.male,
            onboardingComplete: true,
          ),
        ),
      );
      final c = await pump(tester, const AppShell(), w: 400, h: 860);
      await tester.runAsync(
        () => c
            .read(cycleProvider.notifier)
            .updateSettings(const CycleSettings(enabled: true)),
      );
      await tester.pump();
      expect(navLabel('Cycle'), findsNothing);
    });
  });

  group('set up as a woman', () {
    Future<ProviderContainer> setUpAs(WidgetTester tester, String sex) async {
      await tester.runAsync(() => FitStorage.resetForTests());
      final c = await pump(tester, const OnboardingScreen(), h: 900);
      await tester.tap(find.text('Get started'));
      await settle(tester);
      await tester.ensureVisible(find.text(sex));
      await tester.tap(find.text(sex));
      await tester.pump();
      await pickBirthDate(tester);
      await tester.tap(find.text('Next'));
      await settle(tester);
      await tester.tap(find.text('Skip'));
      await settle(tester);
      return c;
    }

    testWidgets('Female: cycle tracking is on, so the Cycle tab shows', (
      tester,
    ) async {
      final c = await setUpAs(tester, 'Female');
      expect(c.read(userProfileProvider).onboardingComplete, isTrue);
      expect(c.read(cycleProvider).settings.enabled, isTrue);
    });

    testWidgets('Male: stays off', (tester) async {
      final c = await setUpAs(tester, 'Male');
      expect(c.read(userProfileProvider).onboardingComplete, isTrue);
      expect(c.read(cycleProvider).settings.enabled, isFalse);
    });

    testWidgets('the goal step fits a small phone without scrolling', (
      tester,
    ) async {
      await tester.runAsync(() => FitStorage.resetForTests());
      await pump(tester, const OnboardingScreen(), w: 360, h: 780);
      await tester.tap(find.text('Get started'));
      await settle(tester);
      await pickBirthDate(tester);
      await tester.tap(find.text('Next'));
      await settle(tester);
      await tester.tap(find.text('Lose weight'));
      await settle(tester);
      expect(find.text('Goal weight'), findsOneWidget);
      final vertical = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      final step = tester
          .stateList<ScrollableState>(vertical)
          .firstWhere(
            (s) => s.context.findRenderObject()!.paintBounds.height > 0,
          );
      expect(step.position.maxScrollExtent, 0);
      // Pace in one sideways row.
      final paces = find.byWidgetPredicate(
        (w) =>
            w is ChoiceChip &&
            w.label is Text &&
            ((w.label as Text).data ?? '').contains('kg/wk'),
      );
      expect(paces, findsNWidgets(3));
      expect(
        tester.getCenter(paces.at(0)).dy,
        tester.getCenter(paces.at(2)).dy,
      );
    });

    test('on but no period yet: Kai asks for the date (until Later)', () {
      const on = CycleSettings(enabled: true);
      final tip = CoachCycle.tip(
        female: true,
        settings: on,
        status: null,
        today: DateTime(2026, 12, 24),
      );
      expect(tip?.text, contains('last period'));
      expect(
        CoachCycle.tip(
          female: true,
          settings: on.copyWith(promptDismissed: true),
          status: null,
          today: DateTime(2026, 12, 24),
        ),
        isNull,
      );
    });

    testWidgets('Today asks for the last period date', (tester) async {
      final c = await pump(
        tester,
        const Scaffold(body: SingleChildScrollView(child: TodayCycleCard())),
      );
      await tester.runAsync(
        () => c.read(cycleProvider.notifier).setEnabled(true),
      );
      await tester.pump();
      expect(find.text('When did your last period start?'), findsOneWidget);
      expect(find.text('Add date'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      expect(find.text('When did your last period start?'), findsNothing);
      expect(c.read(cycleProvider).settings.enabled, isTrue);
    });
  });

  group('cycle reminders', () {
    final today = DateTime(2026, 12, 24);
    final periods = [CyclePeriodRange(start: DateTime(2026, 12, 10))];

    test('1 to 7 days before, kept and clamped', () {
      const s = CycleSettings(enabled: true);
      expect(s.daysBefore, 3);
      expect(s.copyWith(daysBefore: 9).daysBefore, 7);
      expect(s.copyWith(daysBefore: 0).daysBefore, 1);
      final back = CycleSettings.fromMap(s.copyWith(daysBefore: 6).toMap());
      expect(back.daysBefore, 6);
      // Older saved settings have no value: 3 days.
      expect(CycleSettings.fromMap(const {'enabled': true}).daysBefore, 3);
      final st = CycleCalculator.status(
        settings: s.copyWith(daysBefore: 7),
        periods: periods,
        today: today,
      )!;
      expect(st.alertDate, CycleCalculator.addDays(st.nextStart, -7));
    });

    test('your own discreet message, or the default', () {
      const s = CycleSettings(enabled: true);
      expect(s.discreetTitle, 'Fit One check-in');
      final own = s.copyWith(discreetText: '  Self care reminder  ');
      expect(own.discreetTitle, 'Self care reminder');
      expect(
        CycleSettings.fromMap(own.toMap()).discreetTitle,
        'Self care reminder',
      );
      expect(
        s.copyWith(discreetText: 'x' * 60).discreetText.length,
        CycleSettings.maxDiscreetLength,
      );
      final plan = CycleReminders.plan(
        settings: own.copyWith(daysBefore: 7),
        status: CycleCalculator.status(
          settings: own.copyWith(daysBefore: 7),
          periods: [CyclePeriodRange(start: DateTime(2026, 12, 20))],
          today: today,
        ),
        now: today,
      );
      expect(plan, isNotEmpty);
      expect(plan.every((r) => r.title == 'Self care reminder'), isTrue);
      expect(CycleReminders.beforeTitle(1), 'Period expected tomorrow');
      expect(CycleReminders.beforeTitle(5), 'Period expected in about 5 days');
    });

    testWidgets('settings: pick the days and write your own message', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: SingleChildScrollView(child: CycleSettingsCard())),
      );
      await tester.runAsync(
        () => c
            .read(cycleProvider.notifier)
            .updateSettings(const CycleSettings(enabled: true)),
      );
      await tester.pump();
      expect(find.text('Menstrual cycle'), findsOneWidget);
      expect(find.text('Reminder 3 days before'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byTooltip('More days before'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      final more = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('More days before'),
          matching: find.byType(IconButton),
        ),
      );
      expect(more.onPressed, isNull, reason: '7 days is the most');
      expect(find.text('Reminder 7 days before'), findsOneWidget);
      expect(c.read(cycleProvider).settings.daysBefore, 7);
      await tester.tap(find.text('Your own message'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'Self care reminder');
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(cycleProvider).settings.discreetText, 'Self care reminder');
      expect(find.text('"Self care reminder"'), findsOneWidget);
    });
  });

  testWidgets('"When to see a doctor" scrolls into view when opened', (
    tester,
  ) async {
    await pump(
      tester,
      Scaffold(
        body: ListView(
          children: [
            const SizedBox(height: 560),
            CycleDisclaimer(relief: relief),
          ],
        ),
      ),
      h: 700,
    );
    await tester.tap(find.text('When to see a doctor'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final sources = find.textContaining('Sources:');
    expect(sources, findsOneWidget);
    expect(tester.getRect(sources).bottom, lessThanOrEqualTo(700));
  });

  group('email codes', () {
    test('a 6 to 10 digit code', () {
      expect(AuthInput.code(''), 'Enter the code from the email');
      expect(AuthInput.code('12'), 'The code is 6 digits');
      expect(AuthInput.code('12a456'), 'The code is 6 digits');
      expect(AuthInput.code('123456'), isNull);
      expect(AuthInput.code('123 456'), isNull);
      expect(AuthInput.code('12345678'), isNull);
    });

    testWidgets('until codes are on, the popup just says to tap the link', (
      tester,
    ) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEmailCodeDialog(
                context,
                email: 'anu@example.com',
                signup: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Confirm your email'), findsOneWidget);
      expect(
        find.textContaining('Confirm email address', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Verify'), findsNothing);
      expect(find.text('Send again'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Confirm your email'), findsNothing);
    });

    testWidgets('a clear popup after sign-up, with a code box', (tester) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEmailCodeDialog(
                context,
                email: 'anu@example.com',
                signup: true,
                codes: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Confirm your email'), findsOneWidget);
      expect(
        find.textContaining('anu@example.com', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Send again'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '12');
      await tester.tap(find.text('Verify'));
      await tester.pump();
      expect(find.text('The code is 6 digits'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Confirm your email'), findsNothing);
    });
  });

  group('backup', () {
    test('the first open each day backs up; later ones only when stale', () {
      final now = DateTime(2026, 12, 24, 7, 30);
      expect(CloudSyncService.dailyDue(null, now), isTrue);
      expect(CloudSyncService.dailyDue('2026-12-23', now), isTrue);
      expect(CloudSyncService.dailyDue('2026-12-24', now), isFalse);
      expect(CloudSyncService.stale(null, now), isTrue);
      expect(
        CloudSyncService.stale(now.subtract(const Duration(minutes: 5)), now),
        isFalse,
      );
      expect(
        CloudSyncService.stale(now.subtract(const Duration(minutes: 20)), now),
        isTrue,
      );
    });
  });

  test('time-of-day theme is on for new installs (off in tests)', () {
    final src = File('lib/core/storage/fit_storage.dart').readAsStringSync();
    expect(src, contains('auto is bool ? auto : themeAutoByDefault'));
    expect(themeAutoByDefault, isFalse);
  });

  test('no USDA key screen: the built-in key is used', () {
    expect(
      File('lib/features/profile/usda_key_dialog.dart').existsSync(),
      isFalse,
    );
    final settings = File('lib/features/profile/settings_cards.dart')
        .readAsStringSync();
    expect(settings, isNot(contains('USDA food database')));
  });
}
