import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/workout_calories.dart';
import 'package:flutter_test/flutter_test.dart';

UserProfile _p({
  double kg = 74,
  double cm = 172,
  int age = 28,
  BiologicalSex sex = BiologicalSex.male,
}) => UserProfile(
  name: 'T',
  birthYear: DateTime.now().year - age,
  sex: sex,
  heightCm: cm,
  weightKg: kg,
  activityLevel: ActivityLevel.moderate,
  goalType: GoalType.maintain,
);

Exercise _ex(
  String id, {
  WorkoutCategory cat = WorkoutCategory.gym,
  MuscleGroup m = MuscleGroup.chest,
  String name = 'Bench press',
  String reps = '8-12 reps',
}) => Exercise(
  id: id,
  name: name,
  category: cat,
  muscleGroup: m,
  difficulty: DifficultyLevel.beginner,
  equipment: 'x',
  defaultSets: 3,
  defaultReps: reps,
  restSeconds: 90,
  instructions: const [],
);

WorkoutSetLog _set(
  String id,
  int i, {
  int reps = 10,
  double? kg,
  bool done = true,
  bool timed = false,
  SetType type = SetType.working,
}) => WorkoutSetLog(
  exerciseId: id,
  setIndex: i,
  reps: reps,
  weightKg: kg,
  completed: done,
  isTimed: timed,
  setType: type,
);

WorkoutSession _session(
  List<WorkoutSetLog> sets, {
  int elapsed = 0,
  int rest = 0,
}) => WorkoutSession(
  id: 's',
  routineId: 'r',
  routineName: 'R',
  startedAt: DateTime(2026, 1, 1),
  setLogs: sets,
  elapsedSeconds: elapsed,
  restSeconds: rest,
);

void main() {
  final bench = _ex('bench');
  final squat = _ex('squat', m: MuscleGroup.legs, name: 'Squat');
  final profile = _p();

  group('set calories', () {
    test('an unfinished set burns nothing', () {
      expect(
        WorkoutCalories.setKcal(
          set: _set('bench', 0, done: false, kg: 60),
          exercise: bench,
          profile: profile,
        ),
        0,
      );
    });

    test('more reps burn more', () {
      double k(int reps) => WorkoutCalories.setKcal(
        set: _set('bench', 0, reps: reps, kg: 40),
        exercise: bench,
        profile: profile,
      );
      expect(k(15), greaterThan(k(8)));
    });

    test('a heavier load burns more', () {
      double k(double kg) => WorkoutCalories.setKcal(
        set: _set('bench', 0, kg: kg),
        exercise: bench,
        profile: profile,
      );
      expect(k(80), greaterThan(k(20)));
      expect(k(20), greaterThan(k(0)));
    });

    test('big lower-body lifts burn more than arm work', () {
      final curl = _ex('curl', m: MuscleGroup.arms, name: 'Curl');
      double k(Exercise e) => WorkoutCalories.setKcal(
        set: _set(e.id, 0, kg: 30),
        exercise: e,
        profile: profile,
      );
      expect(k(squat), greaterThan(k(curl)));
    });

    test('a heavier person burns more for the same set', () {
      double k(UserProfile p) => WorkoutCalories.setKcal(
        set: _set('squat', 0, kg: 60),
        exercise: squat,
        profile: p,
      );
      expect(k(_p(kg: 95, cm: 180)), greaterThan(k(_p(kg: 60, cm: 165))));
    });

    test('height, age and sex change the result (body information counts)', () {
      double k(UserProfile p) => WorkoutCalories.setKcal(
        set: _set('squat', 0, kg: 60),
        exercise: squat,
        profile: p,
      );
      final base = k(_p());
      expect(k(_p(sex: BiologicalSex.female)), lessThan(base));
      expect(k(_p(age: 60)), lessThan(base));
      expect(k(_p(cm: 190)), greaterThan(base));
    });

    test('warm-up sets cost less and sets to failure cost more', () {
      double k(SetType t) => WorkoutCalories.setKcal(
        set: _set('bench', 0, kg: 50, type: t),
        exercise: bench,
        profile: profile,
      );
      expect(k(SetType.warmup), lessThan(k(SetType.working)));
      expect(k(SetType.failure), greaterThan(k(SetType.working)));
    });

    test('timed sets use seconds, and cardio beats a stretch', () {
      final run = _ex(
        'run',
        cat: WorkoutCategory.cardio,
        name: 'Treadmill running',
        reps: '20 min',
      );
      final stretch = _ex(
        'st',
        cat: WorkoutCategory.cooldown,
        name: 'Chest stretch',
        reps: '30 sec',
      );
      double k(Exercise e, int secs) => WorkoutCalories.setKcal(
        set: _set(e.id, 0, reps: secs, timed: true),
        exercise: e,
        profile: profile,
      );
      expect(k(run, 1200), greaterThan(150));
      expect(k(run, 600), closeTo(k(run, 1200) / 2, 0.01));
      expect(k(run, 60), greaterThan(k(stretch, 60)));
    });

    test('running burns more than walking', () {
      final walk = _ex('w', cat: WorkoutCategory.cardio, name: 'Brisk walk');
      final run = _ex('r', cat: WorkoutCategory.cardio, name: 'Running');
      double k(Exercise e) => WorkoutCalories.setKcal(
        set: _set(e.id, 0, reps: 600, timed: true),
        exercise: e,
        profile: profile,
      );
      expect(k(run), greaterThan(k(walk)));
    });
  });

  group('session calories', () {
    final byId = {'bench': bench, 'squat': squat};

    int total(List<WorkoutSetLog> sets, {int elapsed = 0, int rest = 0}) =>
        WorkoutCalories.sessionKcal(
          session: _session(sets, elapsed: elapsed, rest: rest),
          exerciseById: byId,
          profile: profile,
        );

    test('an empty session burns nothing', () {
      expect(total(const []), 0);
    });

    test('adding finished sets raises it', () {
      final one = [_set('bench', 0, kg: 40)];
      final two = [...one, _set('bench', 1, kg: 40)];
      expect(total(two), greaterThan(total(one)));
    });

    test('rest time and total time both add calories', () {
      final sets = [_set('bench', 0, kg: 40), _set('bench', 1, kg: 40)];
      final quick = total(sets, elapsed: 120, rest: 30);
      final longer = total(sets, elapsed: 1800, rest: 600);
      expect(longer, greaterThan(quick));
    });

    test('a normal 45 minute lifting session is in a believable range', () {
      final sets = [
        for (final id in ['bench', 'squat'])
          for (var i = 0; i < 4; i++) _set(id, i, reps: 10, kg: 50),
      ];
      final kcal = total(sets, elapsed: 45 * 60, rest: 20 * 60);
      expect(kcal, inInclusiveRange(100, 350));
    });

    test('unfinished sets are ignored', () {
      final done = [_set('bench', 0, kg: 40)];
      final plusUndone = [...done, _set('bench', 1, kg: 40, done: false)];
      expect(total(plusUndone), total(done));
    });

    test('exerciseKcal adds up to the sets of that exercise only', () {
      final session = _session([
        _set('bench', 0, kg: 40),
        _set('bench', 1, kg: 40),
        _set('squat', 0, kg: 60),
      ]);
      final b = WorkoutCalories.exerciseKcal(
        exerciseId: 'bench',
        session: session,
        exerciseById: byId,
        profile: profile,
      );
      final one = WorkoutCalories.setKcal(
        set: _set('bench', 0, kg: 40),
        exercise: bench,
        profile: profile,
      );
      expect(b, closeTo(one * 2, 1e-9));
    });
  });
}
