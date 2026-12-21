import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/burn_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/calories_burned.dart';
import 'package:fit_one/core/utils/haptics.dart';
import 'package:fit_one/core/utils/water_reminders.dart';
import 'package:fit_one/core/widgets/macro_intake.dart';
import 'package:fit_one/core/widgets/progress_ring.dart';
import 'package:fit_one/features/profile/water_reminder_sheet.dart';
import 'package:fit_one/features/today/today_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

WorkoutSession _session({
  required DateTime day,
  required int kcal,
  bool finished = true,
  int sets = 3,
}) => WorkoutSession(
  id: 's_${day.microsecondsSinceEpoch}_$kcal',
  routineId: 'r',
  routineName: 'Push',
  startedAt: day,
  finishedAt: finished ? day.add(const Duration(minutes: 40)) : null,
  estimatedCalories: kcal,
  setLogs: [
    for (var i = 0; i < sets; i++)
      WorkoutSetLog(
        exerciseId: 'x',
        setIndex: i,
        reps: 10,
        weightKg: 20,
        completed: true,
      ),
  ],
);

void main() {
  group('BurnedCalories', () {
    final today = DateTime(2026, 5, 4, 18);

    test('adds walking and finished workouts of the same day', () {
      final b = BurnedCalories.forDay(
        day: today,
        steps: 5000,
        weightKg: 70,
        sessions: [
          _session(day: DateTime(2026, 5, 4, 7), kcal: 220),
          _session(day: DateTime(2026, 5, 4, 12), kcal: 80),
        ],
      );
      expect(b.stepsKcal, 200); // 5000 * 0.04
      expect(b.workoutKcal, 300);
      expect(b.total, 500);
    });

    test('ignores other days, unfinished and empty sessions', () {
      final b = BurnedCalories.forDay(
        day: today,
        steps: 0,
        weightKg: 70,
        sessions: [
          _session(day: DateTime(2026, 5, 3, 7), kcal: 400),
          _session(day: DateTime(2026, 5, 4, 7), kcal: 400, finished: false),
          _session(day: DateTime(2026, 5, 4, 8), kcal: 400, sets: 0),
        ],
      );
      expect(b.total, 0);
    });

    test('heavier people burn more per step', () {
      int walk(double kg) => BurnedCalories.forDay(
        day: today,
        steps: 10000,
        weightKg: kg,
        sessions: const [],
      ).stepsKcal;
      expect(walk(90), greaterThan(walk(60)));
    });
  });

  group('WaterReminders', () {
    test('slots are anchored to the start hour and stop before the end', () {
      final slots = WaterReminders.slots(
        now: DateTime(2026, 5, 4, 7),
        intervalMinutes: 120,
        startHour: 9,
        endHour: 21,
      );
      expect(slots.first, DateTime(2026, 5, 4, 9));
      expect(slots.take(6).last, DateTime(2026, 5, 4, 19));
      // The 21:00 slot is not allowed (end is exclusive); next is tomorrow 9.
      expect(slots[6], DateTime(2026, 5, 5, 9));
      // Three days ahead (today and the next two), six a day.
      expect(slots.length, 18);
      expect(slots.length, lessThanOrEqualTo(WaterReminders.maxSlots));
    });

    test('only future slots are kept', () {
      final slots = WaterReminders.slots(
        now: DateTime(2026, 5, 4, 14, 30),
        intervalMinutes: 60,
        startHour: 9,
        endHour: 18,
      );
      expect(slots.first, DateTime(2026, 5, 4, 15));
      expect(slots.take(3).last, DateTime(2026, 5, 4, 17));
      expect(slots[3], DateTime(2026, 5, 5, 9));
    });

    test('goal met today still schedules tomorrow', () {
      final slots = WaterReminders.slots(
        now: DateTime(2026, 5, 4, 10),
        intervalMinutes: 120,
        startHour: 9,
        endHour: 21,
        includeToday: false,
      );
      expect(slots.first, DateTime(2026, 5, 5, 9));
    });

    test('an empty window gives no slots', () {
      expect(
        WaterReminders.slots(
          now: DateTime(2026, 5, 4),
          intervalMinutes: 60,
          startHour: 12,
          endHour: 12,
        ),
        isEmpty,
      );
    });

    test('window keeps at least two hours', () {
      expect(
        WaterReminders.normalizeWindow(start: 20, end: 21, startChanged: true),
        (20, 22),
      );
      expect(
        WaterReminders.normalizeWindow(start: 10, end: 11, startChanged: false),
        (9, 11),
      );
      final (s, e) = WaterReminders.normalizeWindow(
        start: 22,
        end: 23,
        startChanged: true,
      );
      expect(e - s, greaterThanOrEqualTo(WaterReminders.minWindowHours));
      expect(e, lessThanOrEqualTo(WaterReminders.lastHour));
    });

    test('labels and counts', () {
      expect(WaterReminders.formatHour(0), '12:00 AM');
      expect(WaterReminders.formatHour(9), '9:00 AM');
      expect(WaterReminders.formatHour(12), '12:00 PM');
      expect(WaterReminders.formatHour(21), '9:00 PM');
      expect(WaterReminders.formatInterval(120), 'Every 2 h');
      expect(WaterReminders.formatInterval(90), 'Every 1 h 30 min');
      expect(WaterReminders.formatInterval(45), 'Every 45 min');
      expect(
        WaterReminders.perDay(intervalMinutes: 120, startHour: 9, endHour: 21),
        6,
      );
      expect(WaterReminders.nearestInterval(100), 90);
    });
  });

  group('Haptics', () {
    test('never throws, on or off', () {
      Haptics.enabled = true;
      Haptics.light();
      Haptics.medium();
      Haptics.heavy();
      Haptics.selection();
      Haptics.enabled = false;
      Haptics.light();
      Haptics.enabled = true;
    });
  });

  group('screens', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });

    setUp(() async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(
        UserProfile.initial().copyWith(
          name: 'Noufal',
          weightKg: 74,
          heightCm: 172,
          onboardingComplete: true,
        ),
      );
    });

    Future<ProviderContainer> pump(
      WidgetTester tester,
      Widget home, {
      Size size = const Size(390, 900),
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: size,
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.dark(), home: home),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump(const Duration(milliseconds: 100));
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    testWidgets('Today: calories bar, then Water, Active and Weight rings', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: TodayScreen(isWide: false)));
      final rings = find.byType(StatRing);
      expect(rings, findsNWidgets(3));
      // Same row, same size.
      final tops = [
        for (var i = 0; i < 3; i++) tester.getTopLeft(rings.at(i)).dy,
      ];
      expect(tops.every((t) => t == tops.first), isTrue);
      // The water column is taller (quick-add button), the rings are equal.
      final circles = find.descendant(
        of: find.byType(StatRing),
        matching: find.byType(ProgressRing),
      );
      final sizes = [for (var i = 0; i < 3; i++) tester.getSize(circles.at(i))];
      expect(sizes.every((z) => z == sizes.first), isTrue);
      final circleTops = [
        for (var i = 0; i < 3; i++) tester.getTopLeft(circles.at(i)).dy,
      ];
      expect(circleTops.every((t) => t == circleTops.first), isTrue);
      for (final label in ['Water', 'Active', 'Weight']) {
        expect(
          find.descendant(
            of: find.byType(StatRing),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      // Calories is a straight bar above the rings.
      final card = find.byType(CalorieIntakeCard);
      expect(card, findsOneWidget);
      expect(tester.getTopLeft(card).dy, lessThan(tops.first));
      expect(
        find.descendant(
          of: card,
          matching: find.byType(LinearProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('kcal left'), findsOneWidget);
      // Protein, carbs and fat live in Nutrition and the summary, not here.
      expect(find.text('Protein'), findsNothing);
      expect(find.text('Carbs'), findsNothing);
      expect(find.byTooltip('Quick add 250 ml water'), findsOneWidget);
    });

    testWidgets('the three rings hold the value and unit inside', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: TodayScreen(isWide: false)));
      final rings = find.byType(StatRing);
      for (var i = 0; i < 3; i++) {
        expect(
          find.descendant(of: rings.at(i), matching: find.byType(ProgressRing)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: rings.at(0), matching: find.text('ml')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rings.at(1), matching: find.text('min')),
        findsOneWidget,
      );
    });

    testWidgets('Today fits a small phone with large text', (tester) async {
      await pump(
        tester,
        const Scaffold(body: TodayScreen(isWide: false)),
        size: const Size(320, 700),
        textScale: 1.6,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the flame chip shows total calories burned today', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: TodayScreen(isWide: false)),
      );
      expect(find.text('0'), findsWidgets);
      await c
          .read(workoutSessionsProvider.notifier)
          .saveSession(_session(day: DateTime.now(), kcal: 310));
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.read(todayBurnedCaloriesProvider).workoutKcal, 310);
      final chip = find.descendant(
        of: find.byTooltip('Calories burned today'),
        matching: find.text('310'),
      );
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Calories burned today'), findsOneWidget);
      expect(find.text('Walking'), findsOneWidget);
      expect(find.text('Workouts'), findsOneWidget);
      expect(find.text('310 kcal'), findsNWidgets(2));
    });

    testWidgets('water reminder sheet changes interval and hours', (
      tester,
    ) async {
      final c = await pump(tester, const Scaffold(body: WaterReminderSheet()));
      expect(find.text('Every 2 h'), findsOneWidget);
      await tester.tap(find.text('Every 1 h'));
      await tester.pump();
      expect(c.read(userProfileProvider).waterIntervalMinutes, 60);

      await tester.tap(find.byTooltip('First reminder later'));
      await tester.pump();
      expect(c.read(userProfileProvider).wakingStartHour, 10);
      await tester.tap(find.byTooltip('Last reminder before earlier'));
      await tester.pump();
      expect(c.read(userProfileProvider).wakingEndHour, 20);
      expect(find.text('10:00 AM'), findsOneWidget);
      expect(find.text('8:00 PM'), findsOneWidget);
    });

    testWidgets('start hour cannot pass the end hour', (tester) async {
      final c = await pump(tester, const Scaffold(body: WaterReminderSheet()));
      for (var i = 0; i < 14; i++) {
        await tester.tap(
          find.byTooltip('First reminder later'),
          warnIfMissed: false,
        );
        await tester.pump();
      }
      final p = c.read(userProfileProvider);
      expect(
        p.wakingEndHour - p.wakingStartHour,
        greaterThanOrEqualTo(WaterReminders.minWindowHours),
      );
    });

    testWidgets('haptics toggle follows the provider', (tester) async {
      final c = await pump(tester, const Scaffold(body: SizedBox()));
      Haptics.enabled = true;
      await c.read(hapticsEnabledProvider.notifier).set(false);
      expect(Haptics.enabled, isFalse);
      expect(c.read(hapticsEnabledProvider), isFalse);
      expect(FitStorage.loadHapticsEnabled(), isFalse);
      await c.read(hapticsEnabledProvider.notifier).set(true);
      expect(Haptics.enabled, isTrue);
    });
  });
}
