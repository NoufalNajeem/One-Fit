import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/utils/food_search.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.deleteAllData();
  });

  group('Round 4 Workout analytics, prefill, PRs & migration', () {
    const benchEx = Exercise(
      id: 'bench',
      name: 'Barbell Bench Press',
      category: WorkoutCategory.gym,
      muscleGroup: MuscleGroup.chest,
      difficulty: DifficultyLevel.beginner,
      equipment: 'Barbell',
      defaultSets: 3,
      defaultReps: '8–10 reps',
      restSeconds: 90,
      instructions: [],
    );
    const plankEx = Exercise(
      id: 'plank',
      name: 'Plank',
      category: WorkoutCategory.home,
      muscleGroup: MuscleGroup.core,
      difficulty: DifficultyLevel.beginner,
      equipment: 'Body Only',
      defaultSets: 2,
      defaultReps: '30 s',
      restSeconds: 60,
      instructions: [],
    );
    final exById = {'bench': benchEx, 'plank': plankEx};

    test('previous-set lookup matches exact set index from latest finished session of same day plan', () {
      final sessions = [
        WorkoutSession(
          id: 's_other',
          routineId: 'week_day_4',
          routineName: 'Thursday',
          startedAt: DateTime(2026, 12, 18),
          finishedAt: DateTime(2026, 12, 18, 19),
          setLogs: const [
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 0,
              reps: 10,
              weightKg: 70,
              completed: true,
            ),
          ],
        ),
        WorkoutSession(
          id: 's_old',
          routineId: 'week_day_1',
          routineName: 'Push',
          startedAt: DateTime(2026, 12, 7),
          finishedAt: DateTime(2026, 12, 7, 19),
          setLogs: const [
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 0,
              reps: 8,
              weightKg: 50,
              completed: true,
            ),
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 1,
              reps: 8,
              weightKg: 50,
              completed: true,
            ),
          ],
        ),
        WorkoutSession(
          id: 's_latest',
          routineId: 'week_day_1',
          routineName: 'Push',
          startedAt: DateTime(2026, 12, 14),
          finishedAt: DateTime(2026, 12, 14, 19),
          setLogs: const [
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 0,
              reps: 10,
              weightKg: 55,
              completed: true,
            ),
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 1,
              reps: 9,
              weightKg: 55,
              completed: true,
            ),
          ],
        ),
        // In-progress session must be ignored
        WorkoutSession(
          id: 's_active',
          routineId: 'week_day_1',
          routineName: 'Push',
          startedAt: DateTime(2026, 12, 19),
          setLogs: const [
            WorkoutSetLog(
              exerciseId: 'bench',
              setIndex: 0,
              reps: 1,
              weightKg: 99,
              completed: true,
            ),
          ],
        ),
      ];

      final set1 = WorkoutAnalytics.findPreviousSetForDayPlan(
        sessions: sessions,
        routineId: 'week_day_1',
        exerciseId: 'bench',
        setIndex: 1,
      );
      expect(set1?.weightKg, 55);
      expect(set1?.reps, 9);
    });

    test('prefill uses previous set values and leaves first-time session weights null (no 20 kg default)', () {
      const planned = [
        PlannedExercise(
          exerciseId: 'bench',
          targetSets: 2,
          targetRepsMin: 8,
          targetRepsMax: 10,
          restSeconds: 90,
        ),
        PlannedExercise(
          exerciseId: 'plank',
          targetSets: 1,
          targetRepsMin: 45,
          targetRepsMax: 45,
          restSeconds: 60,
        ),
      ];

      // First time: weightKg must be null, reps = targetRepsMax (10), plank marked timed
      final firstTime = WorkoutAnalytics.buildInitialSetLogsForSession(
        routineId: 'week_day_1',
        plannedExercises: planned,
        exerciseById: exById,
        historySessions: const [],
      );
      expect(firstTime.length, 3);
      expect(firstTime[0].weightKg, isNull);
      expect(firstTime[0].reps, 10);
      expect(firstTime[2].isTimed, isTrue);

      // Repeat session: copies previous weights & reps
      final prevSession = WorkoutSession(
        id: 'prev',
        routineId: 'week_day_1',
        routineName: 'Push',
        startedAt: DateTime(2026, 12, 14),
        finishedAt: DateTime(2026, 12, 14, 19),
        setLogs: const [
          WorkoutSetLog(
            exerciseId: 'bench',
            setIndex: 0,
            reps: 9,
            weightKg: 62.5,
            completed: true,
          ),
          WorkoutSetLog(
            exerciseId: 'bench',
            setIndex: 1,
            reps: 8,
            weightKg: 60,
            completed: true,
          ),
        ],
      );
      final prefilled = WorkoutAnalytics.buildInitialSetLogsForSession(
        routineId: 'week_day_1',
        plannedExercises: planned,
        exerciseById: exById,
        historySessions: [prevSession],
      );
      expect(prefilled[0].weightKg, 62.5);
      expect(prefilled[0].reps, 9);
      expect(prefilled[1].weightKg, 60);
      expect(prefilled[1].reps, 8);
    });

    test('summary totals, PR detection, and Epley e1RM compute accurately', () {
      expect(WorkoutAnalytics.calculateE1rm(100, 1), 100);
      expect(
        WorkoutAnalytics.calculateE1rm(60, 10),
        closeTo(60 * (1 + 10 / 30), 0.01),
      );

      final prior = WorkoutSession(
        id: 's1',
        routineId: 'week_day_1',
        routineName: 'Push',
        startedAt: DateTime(2026, 12, 10),
        finishedAt: DateTime(2026, 12, 10, 19),
        setLogs: const [
          WorkoutSetLog(
            exerciseId: 'bench',
            setIndex: 0,
            reps: 8,
            weightKg: 55,
            completed: true,
          ),
        ],
      );
      final current = WorkoutSession(
        id: 's2',
        routineId: 'week_day_1',
        routineName: 'Push',
        startedAt: DateTime(2026, 12, 19, 18, 0),
        finishedAt: DateTime(2026, 12, 19, 18, 45),
        elapsedSeconds: 2700,
        restSeconds: 600,
        setLogs: const [
          WorkoutSetLog(
            exerciseId: 'bench',
            setIndex: 0,
            reps: 8,
            weightKg: 60,
            completed: true,
          ),
          WorkoutSetLog(
            exerciseId: 'bench',
            setIndex: 1,
            reps: 8,
            weightKg: 60,
            completed: true,
          ),
          WorkoutSetLog(
            exerciseId: 'plank',
            setIndex: 0,
            reps: 45,
            completed: true,
            isTimed: true,
          ),
        ],
      );

      final summary = WorkoutAnalytics.computeSessionSummary(
        session: current,
        allSessions: [prior, current],
        exerciseNameById: const {'bench': 'Bench Press', 'plank': 'Plank'},
      );
      expect(summary.durationSeconds, 2700);
      expect(summary.restSeconds, 600);
      expect(summary.activeSeconds, 2100);
      expect(summary.completedSets, 3);
      expect(
        summary.totalReps,
        16,
      ); // plank is timed so excluded from rep count
      expect(summary.totalVolumeKg, closeTo(960, 0.01));
      expect(summary.exerciseTables.length, 2);
      expect(
        summary.prs.any((p) => p.label == 'New best' && p.weightKg == 60),
        isTrue,
      );
    });

    test('progressive overload hints suggest +2.5 kg when top reps hit or +1 rep otherwise', () {
      const planned = PlannedExercise(
        exerciseId: 'bench',
        targetSets: 3,
        targetRepsMin: 8,
        targetRepsMax: 10,
      );

      final allTop = [
        const WorkoutSetLog(
          exerciseId: 'bench',
          setIndex: 0,
          reps: 10,
          weightKg: 60,
          completed: true,
        ),
        const WorkoutSetLog(
          exerciseId: 'bench',
          setIndex: 1,
          reps: 10,
          weightKg: 60,
          completed: true,
        ),
      ];
      expect(
        WorkoutAnalytics.suggestProgressiveOverload(
          planned: planned,
          previousSets: allTop,
        ),
        '+2.5 kg today',
      );
      expect(
        WorkoutAnalytics.suggestProgressiveOverload(
          planned: planned,
          previousSets: allTop,
          unitSystem: UnitSystem.imperial,
        ),
        '+5 lb today',
      );

      final missedOne = [
        const WorkoutSetLog(
          exerciseId: 'bench',
          setIndex: 0,
          reps: 10,
          weightKg: 60,
          completed: true,
        ),
        const WorkoutSetLog(
          exerciseId: 'bench',
          setIndex: 1,
          reps: 8,
          weightKg: 60,
          completed: true,
        ),
      ];
      expect(
        WorkoutAnalytics.suggestProgressiveOverload(
          planned: planned,
          previousSets: missedOne,
        ),
        'Aim for 1 more rep than last time',
      );
    });

    test('legacy WorkoutRoutine migrates exerciseIds into PlannedExercise defaults', () async {
      final legacyMap = {
        'id': 'legacy_r1',
        'name': 'Old routine',
        'exerciseIds': ['barbell_bench_press_medium_grip', 'plank'],
        'weekdays': [1, 3],
        'preferredHour': 18,
        'preferredMinute': 0,
        'createdAt': '2026-12-01T10:00:00.000',
      };
      final migrated = WorkoutRoutine.fromMap(legacyMap);
      expect(migrated.effectivePlannedExercises.length, 2);
      expect(
        migrated.effectivePlannedExercises.first.exerciseId,
        'barbell_bench_press_medium_grip',
      );
      expect(migrated.effectivePlannedExercises.first.targetSets, 3);
      expect(migrated.effectivePlannedExercises.first.targetRepsMin, 8);
      expect(migrated.effectivePlannedExercises.first.targetRepsMax, 12);

      // Starter split persistence via provider
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final splits = WorkoutAnalytics.starterSplitTemplates();
      await container
          .read(routinesProvider.notifier)
          .applySplitTemplate(splits.first); // Push / Pull / Legs
      final weekly = container.read(weeklyDayPlansProvider);
      expect(weekly.length, 7);
      expect(weekly[0].displayLabel, 'Push');
      expect(weekly[6].isRestDay, isTrue);
    });
  });

  group('Round 4 Manglish food search', () {
    late List<FoodItem> catalogFoods;

    setUpAll(() {
      final raw = File('assets/data/foods.json').readAsStringSync();
      catalogFoods = (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<dynamic, dynamic>>()
          .map(FoodItem.fromMap)
          .toList();
    });

    test('normalizeManglish applies orthographic collapsing & vowel/digraph equivalents', () {
      expect(normalizeManglish('pazhamppori'), normalizeManglish('pazhampori'));
      expect(normalizeManglish('pazham'), normalizeManglish('palam'));
      expect(normalizeManglish('pazam'), normalizeManglish('palam'));
      expect(normalizeManglish('meen'), normalizeManglish('min'));
      expect(normalizeManglish('aapam'), normalizeManglish('appam'));
      expect(normalizeManglish('nool puttu'), 'nulputu');
      expect(normalizeManglish('noolputtu'), normalizeManglish('nool puttu'));
      expect(normalizeManglish('thoran'), normalizeManglish('toran'));
    });

    test('every Manglish & spelling variant example resolves its expected Kerala dish', () {
      final checks = <String, String>{
        'putt': 'kerala_rice_puttu',
        'puttu podi': 'kerala_rice_puttu',
        'kadla curry': 'kerala_kadala_curry',
        'kadala kari': 'kerala_kadala_curry',
        'aapam': 'kerala_appam',
        'vellayappam': 'kerala_appam',
        'noolputtu': 'kerala_idiyappam',
        'string hoppers': 'kerala_idiyappam',
        'pazhampori': 'kerala_pazham_pori',
        'ethakka appam': 'kerala_pazham_pori',
        'meen mulakittathu': 'kerala_meen_curry',
        'meen fry': 'kerala_meen_varuthathu',
        'maracheeni': 'kerala_kappa_boiled',
        'kappa vevichathu': 'kerala_kappa_puzhukku',
        'barotta': 'kerala_malabar_parotta',
        'porotta': 'kerala_malabar_parotta',
        'beef olathiyathu': 'kerala_beef_ularthiyathu',
        'kozhi curry': 'kerala_chicken_curry',
        'mutta roast': 'kerala_egg_roast',
        'chaala': 'kerala_mathi_fry',
        'ayala': 'kerala_ayala_curry',
        'konju': 'kerala_chemmeen_curry',
        'chai': 'kerala_chaya',
        'kattan chaya': 'kerala_kattan_chaya',
        'sambharam': 'kerala_moru_drink',
        'matta choru': 'kerala_matta_rice',
        'ney choru': 'kerala_ghee_rice',
        'kanji': 'kerala_kanji_payar',
        'parippukari': 'kerala_parippu_curry',
        'cherupayar': 'kerala_cherupayar_curry',
        'aviyal': 'kerala_avial',
        'thoren': 'kerala_cabbage_thoran',
        'chammanthi': 'kerala_coconut_chutney',
        'paysam': 'kerala_pal_payasam',
        'sambhar': 'kerala_sambar',
      };

      for (final entry in checks.entries) {
        final results = searchFoods(foods: catalogFoods, query: entry.key);
        expect(
          results.any((r) => r.food.id == entry.value),
          isTrue,
          reason: 'Expected "${entry.key}" to match ${entry.value}',
        );
      }
    });

    test('fuzzy typo matching respects distance bounds and ranks exact > prefix > contains > fuzzy', () {
      // Exact alias vs fuzzy typo ("barota" vs "parotta")
      final typoShort = searchFoods(
        foods: catalogFoods,
        query: 'kadla',
      ); // dist 1 from kadala (5 chars)
      expect(typoShort.any((r) => r.food.id == 'kerala_kadala_curry'), isTrue);

      final typoLong = searchFoods(
        foods: catalogFoods,
        query: 'avialam',
      ); // dist 2 from aviyal (7 chars)
      expect(typoLong.any((r) => r.food.id == 'kerala_avial'), isTrue);

      // Verify ranking order on custom dataset: Exact > Prefix > Contains > Fuzzy
      const fExact = FoodItem(
        id: 'f1',
        name: 'Appam',
        category: 'Kerala',
        servingLabel: '1',
        servingGrams: 60,
        calories: 100,
        proteinG: 2,
        carbsG: 20,
        fatG: 1,
        note: '',
      );
      const fPrefix = FoodItem(
        id: 'f2',
        name: 'Appam masala combo',
        category: 'Kerala',
        servingLabel: '1',
        servingGrams: 100,
        calories: 180,
        proteinG: 4,
        carbsG: 30,
        fatG: 4,
        note: '',
      );
      const fContains = FoodItem(
        id: 'f3',
        name: 'Special vellayappam meal',
        category: 'Kerala',
        servingLabel: '1',
        servingGrams: 150,
        calories: 220,
        proteinG: 5,
        carbsG: 35,
        fatG: 5,
        note: '',
      );
      const fFuzzy = FoodItem(
        id: 'f4',
        name: 'Appom',
        category: 'Kerala',
        servingLabel: '1',
        servingGrams: 60,
        calories: 100,
        proteinG: 2,
        carbsG: 20,
        fatG: 1,
        note: '',
      );

      final ranked = searchFoods(
        foods: const [fFuzzy, fContains, fPrefix, fExact],
        query: 'appam',
      );
      expect(ranked.map((r) => r.food.id).toList(), ['f1', 'f2', 'f3', 'f4']);
    });
  });
}
