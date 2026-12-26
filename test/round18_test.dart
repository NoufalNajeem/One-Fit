import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/goal_weight.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/profile_edit.dart';
import 'package:fit_one/core/utils/step_sources.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

UserProfile _profile({
  GoalType goal = GoalType.gain,
  GoalPace pace = GoalPace.mild,
}) => UserProfile(
  name: 'Noufal',
  birthYear: 2001,
  sex: BiologicalSex.male,
  heightCm: 170,
  weightKg: 70,
  activityLevel: ActivityLevel.moderate,
  goalType: goal,
  goalPace: pace,
  onboardingComplete: true,
);

FoodLogEntry _log(
  String name,
  MealSlot slot,
  double kcal,
  double fat, {
  double protein = 5,
}) => FoodLogEntry(
  id: name,
  foodId: name,
  foodName: name,
  servingLabel: '1',
  mealSlot: slot,
  servings: 1,
  calories: kcal,
  proteinG: protein,
  carbsG: 10,
  fatG: fat,
  loggedAt: DateTime(2026, 12, 21, 12),
);

CoachData _data({
  List<FoodLogEntry> logs = const [],
  double kcal = 1200,
  double protein = 60,
  int water = 1000,
  int steps = 6000,
  int? hr = 72,
}) => CoachData(
  name: 'Noufal',
  now: DateTime(2026, 12, 21, 18),
  goal: GoalType.lose,
  kcalTarget: 2100,
  proteinTarget: 150,
  carbsTarget: 240,
  fatTarget: 60,
  kcalEaten: kcal,
  proteinEaten: protein,
  carbsEaten: 150,
  fatEaten: 70,
  foodLogs: logs,
  waterMl: water,
  waterGoalMl: 2700,
  steps: steps,
  stepGoal: 10000,
  stepSource: 'Noise',
  activeMinutes: 40,
  burnedKcal: 300,
  latestHeartRate: hr,
  latestHeartRateAt: DateTime(2026, 12, 21, 17, 15),
  maxHeartRate: hr == null ? null : 118,
  minHeartRate: hr == null ? null : 63,
  sleepMinutes: 400,
  workoutsThisWeek: 2,
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  group('Goal and pace', () {
    test('gaining shows surplus paces only, losing shows deficit paces', () {
      expect(GoalPace.optionsFor(GoalType.gain), [
        GoalPace.mild,
        GoalPace.moderate,
      ]);
      expect(GoalPace.optionsFor(GoalType.lose), GoalPace.values);
      expect(GoalPace.optionsFor(GoalType.maintain), isEmpty);
      for (final p in GoalPace.optionsFor(GoalType.gain)) {
        expect(p.labelFor(GoalType.gain), contains('+'));
        expect(p.labelFor(GoalType.gain).toLowerCase(), isNot(contains('cut')));
      }
      for (final p in GoalPace.optionsFor(GoalType.lose)) {
        expect(p.labelFor(GoalType.lose), contains('-'));
      }
    });

    test('a fast pace is not allowed for gaining', () {
      expect(
        GoalPace.fitFor(GoalType.gain, GoalPace.steady),
        GoalPace.moderate,
      );
      expect(GoalPace.fitFor(GoalType.lose, GoalPace.steady), GoalPace.steady);
      expect(GoalPace.steady.kcalFor(GoalType.gain), 500);
      expect(GoalPace.mild.kcalFor(GoalType.gain), 250);
      expect(GoalPace.mild.kcalFor(GoalType.maintain), 0);
    });

    test('gain adds calories above maintenance, lose takes them away', () {
      final gain = HealthCalculators.buildNutritionPlan(_profile());
      final lose = HealthCalculators.buildNutritionPlan(
        _profile(goal: GoalType.lose),
      );
      final keep = HealthCalculators.buildNutritionPlan(
        _profile(goal: GoalType.maintain),
      );
      expect(gain.targetCalories, closeTo(keep.targetCalories + 250, 1));
      expect(lose.targetCalories, closeTo(keep.targetCalories - 250, 1));
      // An old saved "fast gain" is capped at +500.
      final fast = HealthCalculators.buildNutritionPlan(
        _profile(pace: GoalPace.steady),
      );
      expect(fast.targetCalories, closeTo(keep.targetCalories + 500, 1));
    });

    test('weeks to a gain goal use the gain surplus', () {
      expect(
        GoalWeight.weeksToGoal(
          goal: GoalType.gain,
          currentKg: 70,
          goalKg: 72,
          pace: GoalPace.steady,
        ),
        GoalWeight.weeksToGoal(
          goal: GoalType.gain,
          currentKg: 70,
          goalKg: 72,
          pace: GoalPace.moderate,
        ),
      );
    });

    test('changing the goal keeps the Recomp goal and pace in step', () {
      final cut = _profile(
        goal: GoalType.lose,
        pace: GoalPace.steady,
      ).copyWith(bodyGoal: BodyGoal.cut);
      final toGain = ProfileEdit.normalise(
        cut,
        cut.copyWith(goalType: GoalType.gain),
      );
      expect(toGain.bodyGoal, BodyGoal.leanBulk);
      expect(toGain.goalPace, GoalPace.moderate);
      // Lose fat is the Recomp cut; plain Lose weight has no Recomp goal.
      final toFatLoss = ProfileEdit.normalise(
        toGain,
        toGain.copyWith(goalType: GoalType.fatLoss),
      );
      expect(toFatLoss.bodyGoal, BodyGoal.cut);
      expect(toFatLoss.goalPace, GoalPace.moderate);
      final toLose = ProfileEdit.normalise(
        toGain,
        toGain.copyWith(goalType: GoalType.lose),
      );
      expect(toLose.bodyGoal, isNull);
      final toKeep = ProfileEdit.normalise(
        toGain,
        toGain.copyWith(goalType: GoalType.maintain),
      );
      expect(toKeep.bodyGoal, isNull);
    });
  });

  group('Phone and watch steps', () {
    test('watch steps at the last check plus live phone steps since; never both totals', () {
      // Your case: phone started counting late (0), watch had 4,183.
      expect(
        StepSources.combine(
          phone: 0,
          manual: 0,
          health: 4183,
          healthSource: 'Noise',
          phoneAtHealthSync: 0,
        ),
        (4183, 'Noise'),
      );
      // 250 phone steps walked since that check are added live.
      expect(
        StepSources.combine(
          phone: 250,
          manual: 0,
          health: 4183,
          healthSource: 'Noise',
          phoneAtHealthSync: 0,
        ),
        (4433, 'Noise + phone'),
      );
      // Next check: the watch total now includes that walk; the top-up restarts.
      expect(
        StepSources.combine(
          phone: 250,
          manual: 0,
          health: 4460,
          healthSource: 'Noise',
          phoneAtHealthSync: 250,
        ),
        (4460, 'Noise'),
      );
      // The phone's own total wins if it is higher (watch not worn).
      expect(
        StepSources.combine(
          phone: 6000,
          manual: 0,
          health: 4183,
          healthSource: 'Noise',
          phoneAtHealthSync: 5900,
        ),
        (6000, 'Phone'),
      );
      // No Health data: phone plus manual steps.
      expect(StepSources.combine(phone: 3000, manual: 500), (3500, 'Phone'));
    });

    test('the best single app is used, not the sum of apps, and Fit One is ignored', () {
      expect(
        StepSources.bestSource({
          'Noise': 6994,
          'Samsung Health': 5300,
          'com.fitone.app': 9000,
        }),
        (6994, 'Noise'),
      );
      expect(StepSources.bestSource({}), isNull);
    });

    test('per-source counts are saved with the day', () {
      final s = StepSnapshot(
        dateKey: '2026-12-21',
        steps: 6994,
        activeMinutes: 70,
        updatedAt: DateTime(2026, 12, 21, 17),
        phoneSteps: 5200,
        healthSteps: 6994,
        manualSteps: 100,
        stepSource: 'Noise',
      );
      final back = StepSnapshot.fromMap(s.toMap());
      expect(back.phoneSteps, 5200);
      expect(back.healthSteps, 6994);
      expect(back.manualSteps, 100);
      expect(back.stepSource, 'Noise');
      final old = StepSnapshot.fromMap({'dateKey': 'x', 'steps': 10});
      expect(old.phoneSteps, isNull);
      expect(old.manualSteps, 0);
    });
  });

  group('Ask Fit One', () {
    test('understands everyday questions', () {
      expect(CoachEngine.topicOf("Today's summary"), CoachTopic.summary);
      expect(CoachEngine.topicOf('What am I short on?'), CoachTopic.lacking);
      expect(CoachEngine.topicOf('what did I overdo?'), CoachTopic.over);
      expect(CoachEngine.topicOf('steps to go'), CoachTopic.steps);
      expect(CoachEngine.topicOf('how much vellam'), CoachTopic.water);
      expect(CoachEngine.topicOf('current heart rate'), CoachTopic.heart);
      expect(
        CoachEngine.topicOf('which was my fattiest meal'),
        CoachTopic.fattiest,
      );
      expect(CoachEngine.topicOf('what should i eat now'), CoachTopic.suggest);
      expect(CoachEngine.topicOf('protein?'), CoachTopic.protein);
      expect(CoachEngine.topicOf('how did i sleep'), CoachTopic.sleep);
      expect(CoachEngine.topicOf('blah'), CoachTopic.help);
    });

    test('answers come from the data, with real numbers', () {
      final d = _data(
        logs: [
          _log('Malabar Parotta', MealSlot.breakfast, 888, 34.5),
          _log('Egg whites', MealSlot.lunch, 69, 0.2, protein: 14),
        ],
      );
      expect(
        CoachEngine.answer('steps to go', d).text,
        contains('4,000 to go'),
      );
      expect(CoachEngine.answer('water', d).text, contains('1,700 ml more'));
      final heart = CoachEngine.answer('heart rate', d).text;
      expect(heart, contains('72 bpm'));
      expect(heart, contains('Highest today: 118'));
      expect(heart, contains('5:15 PM'));
      final fat = CoachEngine.answer('fattiest meal', d).text;
      expect(fat, contains('Breakfast'));
      expect(fat, contains('Malabar Parotta'));
      final short = CoachEngine.answer('what am I short on', d).text;
      expect(short, contains('protein'));
      expect(CoachEngine.answer('what did i overdo', d).text, contains('fat'));
      final summary = CoachEngine.answer('summary', d).text;
      expect(summary, contains('1,200 of 2,100 kcal'));
      expect(summary, contains('Noise'));
    });

    test('never invents missing data', () {
      final d = _data(hr: null);
      expect(
        CoachEngine.answer('heart rate', d).text,
        contains('No heart rate'),
      );
      expect(
        CoachEngine.answer('fattiest meal', d).text,
        contains('No food logged'),
      );
      expect(
        CoachEngine.answer('summary', d).text,
        isNot(contains('Heart rate')),
      );
    });

    testWidgets('the chat answers a tapped question', (tester) async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(_profile(goal: GoalType.lose));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: CoachSheet()),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      expect(find.textContaining('Noufal! 👋'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Here is your day'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'water');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.textContaining('ml'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
