import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/activity_provider.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/providers/diet_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:fit_one/features/today/daily_summary.dart';
import 'package:fit_one/features/workouts/exercise_progress_sheet.dart';
import 'package:fit_one/features/workouts/session_player_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

const out = '/tmp/claude-1000/s/060310263408/scratchpad/linkedin/raw';
final k = GlobalKey();

class _DemoActivity extends ActivityNotifier {
  @override
  ActivityState build() => ActivityState(
    dateKey: FitStorage.dateKey(DateTime.now()),
    todaySteps: 8420,
    activeMinutes: 46,
    lastMovementAt: DateTime.now(),
    idleAlertActive: false,
    pedometerAvailable: true,
    isPaused: false,
    healthSyncedAt: null,
    statusNote: '',
    phoneSteps: 8420,
  );
}

late List<FoodItem> foods;
late List<Exercise> exercises;

FoodItem food(String id) => foods.firstWhere((f) => f.id == id);

Future<void> logAt(String id, DateTime at, MealSlot meal, [double servings = 1]) async {
  final f = food(id);
  await FitStorage.addFoodLog(FoodLogEntry(
    id: 'f_${at.microsecondsSinceEpoch}_$id',
    foodId: f.id,
    foodName: f.name,
    servingLabel: f.servingLabel,
    mealSlot: meal,
    servings: servings,
    calories: f.calories * servings,
    proteinG: f.proteinG * servings,
    carbsG: f.carbsG * servings,
    fatG: f.fatG * servings,
    loggedAt: at,
  ));
}

Future<void> seed({bool female = false}) async {
  await FitStorage.resetForTests();
  rootBundle.clear();
  final now = DateTime.now();
  await FitStorage.saveProfile(UserProfile.initial().copyWith(
    name: female ? 'Anu' : 'Noufal',
    sex: female ? BiologicalSex.female : BiologicalSex.male,
    birthDate: female ? DateTime(1998, 6, 2) : DateTime(2000, 4, 14),
    weightKg: female ? 58 : 74.5,
    heightCm: female ? 160 : 170,
    goalType: GoalType.fatLoss,
    goalPace: GoalPace.moderate,
    goalWeightKg: female ? 54 : 70,
    activityLevel: ActivityLevel.moderate,
    onboardingComplete: true,
    foodPattern: DietPattern.nonveg,
  ));
  await FitStorage.savePermissionsPrompted();
  await FitStorage.saveTourDone();
  await FitStorage.saveCycleAutoOnDone();
  final r = Random(11);
  // A month of meals and steps.
  for (var i = 1; i <= 30; i++) {
    final d = DateTime(now.year, now.month, now.day - i);
    if (i % 11 == 5) continue;
    await logAt('kerala_rice_puttu', DateTime(d.year, d.month, d.day, 8), MealSlot.breakfast, 1.5);
    await logAt('kerala_kadala_curry', DateTime(d.year, d.month, d.day, 8, 5), MealSlot.breakfast);
    await logAt('egg_whole_boiled', DateTime(d.year, d.month, d.day, 8, 6), MealSlot.breakfast);
    await logAt('kerala_matta_rice', DateTime(d.year, d.month, d.day, 13), MealSlot.lunch, 1.5 + r.nextInt(2) * 0.5);
    await logAt('kerala_meen_curry', DateTime(d.year, d.month, d.day, 13, 5), MealSlot.lunch);
    await logAt('kerala_cabbage_thoran', DateTime(d.year, d.month, d.day, 13, 6), MealSlot.lunch);
    await logAt('kerala_curd_cup', DateTime(d.year, d.month, d.day, 13, 7), MealSlot.lunch);
    await logAt('kerala_nendran_banana', DateTime(d.year, d.month, d.day, 17), MealSlot.snack);
    if (r.nextBool()) await logAt('whey_protein_isolate', DateTime(d.year, d.month, d.day, 18), MealSlot.snack);
    await logAt(i.isEven ? 'chicken_breast_grilled' : 'kerala_chicken_curry', DateTime(d.year, d.month, d.day, 20), MealSlot.dinner);
    await logAt('kerala_appam', DateTime(d.year, d.month, d.day, 20, 2), MealSlot.dinner, 2);
    await FitStorage.saveStepSnapshot(StepSnapshot(dateKey: FitStorage.dateKey(d), steps: 5200 + r.nextInt(6500), activeMinutes: 30 + r.nextInt(40), updatedAt: d));
  }
  // Today so far.
  final t = DateTime(now.year, now.month, now.day);
  await logAt('kerala_rice_puttu', t.add(const Duration(hours: 8)), MealSlot.breakfast);
  await logAt('kerala_kadala_curry', t.add(const Duration(hours: 8, minutes: 2)), MealSlot.breakfast);
  await logAt('egg_whole_boiled', t.add(const Duration(hours: 8, minutes: 3)), MealSlot.breakfast);
  await logAt('kerala_matta_rice', t.add(const Duration(hours: 13)), MealSlot.lunch);
  await logAt('kerala_meen_curry', t.add(const Duration(hours: 13, minutes: 1)), MealSlot.lunch);
  await logAt('kerala_cabbage_thoran', t.add(const Duration(hours: 13, minutes: 2)), MealSlot.lunch);
  await logAt('kerala_curd_cup', t.add(const Duration(hours: 13, minutes: 3)), MealSlot.lunch);
  for (var i = 0; i < 6; i++) {
    await FitStorage.addWaterLog(WaterLogEntry(id: 'w$i', amountMl: 250, loggedAt: t.add(Duration(hours: 7 + i * 2))));
  }
  // Weigh-ins: 76.8 down to 74.5.
  for (var w = 0; w < 9; w++) {
    final d = DateTime(now.year, now.month, now.day - 56 + w * 7);
    await FitStorage.upsertWeightEntry(WeightEntry(dateKey: FitStorage.dateKey(d), weightKg: 76.8 - w * 0.29, recordedAt: d));
  }
  // Workouts: push / pull / legs over five weeks.
  String ex(String name) => exercises.firstWhere((e) => e.name == name).id;
  final days = [
    ['Barbell Bench Press - Medium Grip', 'Incline Dumbbell Press', 'Side Lateral Raise'],
    ['Pullups', 'Bent Over Barbell Row', 'Barbell Curl'],
    ['Barbell Squat', 'Romanian Deadlift', 'Standing Calf Raises'],
  ];
  var n = 0;
  for (var i = 35; i >= 1; i -= 2) {
    final d = DateTime(now.year, now.month, now.day - i, 18);
    final list = days[n % 3];
    final prog = n ~/ 3;
    await FitStorage.saveSession(WorkoutSession(
      id: 'ws$n',
      routineId: 'r${n % 3}',
      routineName: ['Push', 'Pull', 'Legs'][n % 3],
      dayLabel: ['Push', 'Pull', 'Legs'][n % 3],
      startedAt: d,
      finishedAt: d.add(const Duration(minutes: 55)),
      setLogs: [
        for (final name in list)
          for (var s = 0; s < 3; s++)
            WorkoutSetLog(exerciseId: ex(name), setIndex: s, reps: 10 - s, weightKg: (name.contains('Squat') ? 60.0 : name.contains('Bench') ? 45.0 : 20.0) + prog * 2.5, completed: true, completedAt: d.add(Duration(minutes: s * 3))),
      ],
      elapsedSeconds: 3300,
      estimatedCalories: 260 + r.nextInt(80),
    ));
    n++;
  }
}

Future<ProviderContainer> pumpApp(WidgetTester t, Widget home, {bool dark = false}) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(RepaintBoundary(
    key: k,
    child: MediaQuery(
      data: const MediaQueryData(size: Size(390, 844), devicePixelRatio: 3, disableAnimations: true, padding: EdgeInsets.only(top: 24)),
      child: ProviderScope(
        overrides: [activityProvider.overrideWith(_DemoActivity.new)],
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: dark ? AppTheme.dark() : AppTheme.light(), home: home),
      ),
    ),
  ));
  await t.runAsync(() => GoogleFonts.pendingFonts());
  await settle(t, 10);
  return ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
}

late WidgetTester _t;
Future<void> settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> shot(WidgetTester t, String name) async {
  await settle(t, 3);
  final b = t.renderObject<RenderRepaintBoundary>(find.byKey(k));
  await t.runAsync(() async {
    final img = await b.toImage(pixelRatio: 3);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    final l = FontLoader('packages/lucide_icons_flutter/Lucide')
      ..addFont(File('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.5/assets/lucide.ttf')
          .readAsBytes().then((b) => ByteData.view(b.buffer)));
    await l.load();
    foods = (jsonDecode(File('assets/data/foods.json').readAsStringSync()) as List).cast<Map>().map(FoodItem.fromMap).toList();
    exercises = (jsonDecode(File('assets/data/exercises.json').readAsStringSync()) as List).whereType<Map>().map(Exercise.fromMap).toList();
    Directory(out).createSync(recursive: true);
  });

  Future<ProviderContainer> shell(WidgetTester t) async {
    await t.runAsync(seed);
    final c = await pumpApp(t, const AppShell());
    await t.runAsync(() => c.read(bundledExercisesProvider.future));
    final split = WorkoutAnalytics.starterSplitTemplates().firstWhere((s) => s.name.toLowerCase().contains('push'));
    await t.runAsync(() => c.read(routinesProvider.notifier).applySplitTemplate(split));
    await settle(t);
    return c;
  }

  testWidgets('today', (t) async {
    await shell(t);
    await shot(t, 'today');
  });

  testWidgets('nutrition', (t) async {
    final c = await shell(t);
    c.read(navTabProvider.notifier).select(AppTab.nutrition);
    await settle(t);
    await shot(t, 'nutrition_log');
    await t.tap(find.text('Food search'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'puttu');
    await settle(t);
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await shot(t, 'food_search');
    await t.tap(find.text('Calculator'));
    await settle(t);
    await shot(t, 'calculator');
  });

  testWidgets('diet', (t) async {
    final c = await shell(t);
    await t.runAsync(() => c.read(dietPlanProvider.notifier).create(const DietPreferences(pattern: DietPattern.nonveg)));
    c.read(navTabProvider.notifier).select(AppTab.nutrition);
    await settle(t);
    await t.tap(find.text('Your diet'));
    await settle(t);
    await shot(t, 'your_diet');
  });

  testWidgets('workouts', (t) async {
    final c = await shell(t);
    c.read(navTabProvider.notifier).select(AppTab.workouts);
    await settle(t);
    await shot(t, 'workouts_plan');
  });

  testWidgets('session', (t) async {
    await t.runAsync(seed);
    final list = [for (final n in ['Barbell Bench Press - Medium Grip', 'Incline Dumbbell Press', 'Side Lateral Raise']) exercises.firstWhere((e) => e.name == n)];
    final st = DateTime.now().subtract(const Duration(minutes: 24));
    final s = WorkoutSession(id: 'live', routineId: 'r0', routineName: 'Push', dayLabel: 'Push', startedAt: st, lastTickAt: DateTime.now(),
      setLogs: [
        for (final (j, e) in list.indexed)
          for (var i = 0; i < 3; i++)
            WorkoutSetLog(exerciseId: e.id, setIndex: i, reps: 10, weightKg: j == 0 ? 55 : 20, completed: j == 0 || (j == 1 && i == 0), completedAt: (j == 0 || (j == 1 && i == 0)) ? st.add(Duration(minutes: j * 8 + i * 3)) : null),
      ],
      exerciseOrder: [for (final e in list) e.id], elapsedSeconds: 1440, phase: 'workout');
    await pumpApp(t, SessionPlayerScreen(session: s, exercises: list, includeWarmup: false));
    await t.tap(find.text('Start workout'));
    await settle(t, 10);
    await shot(t, 'session');
  });

  testWidgets('demo', (t) async {
    await t.runAsync(seed);
    final squat = exercises.firstWhere((e) => e.name == 'Barbell Squat');
    await pumpApp(t, Scaffold(body: Builder(builder: (ctx) => Center(child: TextButton(onPressed: () => showExerciseDetailAndProgress(ctx, squat), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await settle(t, 10);
    await shot(t, 'move_demo');
  });

  testWidgets('summary week', (t) async {
    await t.runAsync(seed);
    await pumpApp(t, const DailySummaryScreen(initialView: SummaryView.week));
    await shot(t, 'summary_week');
  });

  testWidgets('summary day', (t) async {
    await t.runAsync(seed);
    final c = await pumpApp(t, const DailySummaryScreen());
    c.read(userProfileProvider);
    await t.tap(find.text(DateTime.now().subtract(const Duration(days: 1)).day.toString()).first);
    await settle(t);
    await shot(t, 'summary_day');
  });

  for (final (name, q) in [('kai_eat', 'What should I eat?'), ('kai_deficit', 'Am I in a deficit this week?'), ('kai_open', 'Where is the calculator?')]) {
    testWidgets(name, (t) async {
      final c = await shell(t);
      await t.runAsync(() => c.read(bundledFoodsProvider.future));
      await settle(t, 2);
      showCoachSheet(t.element(find.byType(AppShell)), ask: q);
      await settle(t, 16);
      await shot(t, name);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('progress', (t) async {
    final c = await shell(t);
    c.read(navTabProvider.notifier).select(AppTab.profile);
    await settle(t);
    await t.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await settle(t);
    await shot(t, 'progress');
  });

  testWidgets('cycle', (t) async {
    await t.runAsync(() => seed(female: true));
    final c = await pumpApp(t, const AppShell());
    final now = DateTime.now();
    await t.runAsync(() => c.read(cycleProvider.notifier).completeSetup(
      lastStart: DateTime(now.year, now.month, now.day - 9), cycleLength: 28, periodLength: 5, irregular: false,
      notifyBefore: true, notifyExpected: true, discreet: true));
    c.read(navTabProvider.notifier).select(AppTab.cycle);
    await settle(t);
    await shot(t, 'cycle');
  });

  testWidgets('dark today', (t) async {
    await t.runAsync(seed);
    await pumpApp(t, const AppShell(), dark: true);
    await shot(t, 'today_dark');
  });
}
