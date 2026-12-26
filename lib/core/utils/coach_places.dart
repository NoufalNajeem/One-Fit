import 'coach_engine.dart';
import 'coach_skills.dart';
import 'energy_balance.dart';

/// Every page Kai can take the person to.
enum CoachPlace {
  today('Today'),
  dailySummary('Daily summary'),
  balanceWeek('This week\'s balance'),
  balanceMonth('This month\'s balance'),
  dailyLog('Daily log'),
  foodSearch('Food search'),
  yourDiet('Your diet'),
  calculator('Calculator'),
  workoutsPlan('Workout plan'),
  exercises('Exercises'),
  workoutHistory('Workout history'),
  progress('Progress'),
  recomp('Recomp'),
  settings('Settings'),
  guide('Guide'),
  editProfile('Edit profile'),
  learn('Learn'),
  tour('App tour'),
  cycle('Cycle tracker'),
  reliefHub('Relief hub');

  const CoachPlace(this.label);
  final String label;
}

class _Place {
  const _Place(this.place, this.keywords, this.text);

  final CoachPlace place;

  /// Phrases that point here (lower case); the longest match wins.
  final List<String> keywords;

  /// One or two lines on what is there.
  final String text;
}

/// "Where is...", "open...", "how do I change..." and deficit or surplus
/// questions: Kai says where it is and gives a button that opens it, so
/// nobody has to hunt through the app. Pure, so tested.
abstract final class CoachPlaces {
  static CoachAction action(CoachPlace p, [String? label]) => CoachAction(
    CoachActionKind.openPlace,
    label ?? 'Open ${p.label}',
    place: p,
  );

  static const _places = <_Place>[
    _Place(
      CoachPlace.dailySummary,
      [
        'daily summary',
        'day summary',
        'summary',
        'calorie balance',
        'energy balance',
        'calories in and out',
        'deficit page',
        'surplus page',
      ],
      'Today > Daily summary: your calorie balance (deficit or surplus) by day, week and month, plus steps, macros, water and workouts.',
    ),
    _Place(
      CoachPlace.balanceWeek,
      [
        'weekly balance',
        'week balance',
        'weekly deficit',
        'weekly surplus',
        'week deficit',
      ],
      'Daily summary > Week: this week\'s deficit or surplus, the average day against your plan, and a bar for each day.',
    ),
    _Place(
      CoachPlace.balanceMonth,
      [
        'monthly balance',
        'month balance',
        'monthly deficit',
        'monthly surplus',
        'month deficit',
      ],
      'Daily summary > Month: this month\'s deficit or surplus, day by day, with your weigh-ins as a check.',
    ),
    _Place(
      CoachPlace.dailyLog,
      [
        'daily log',
        'food log',
        'food diary',
        'food history',
        'meal log',
        'what i logged',
        'edit food',
        'delete food',
        'remove food',
        'log yesterday',
        'past day',
        'another day',
      ],
      'Nutrition > Daily log: every meal of the day. Use the arrows or the date to go to another day; tap a food to change or delete it.',
    ),
    _Place(
      CoachPlace.foodSearch,
      [
        'food search',
        'search food',
        'find food',
        'log food',
        'add food',
        'scan barcode',
        'barcode',
        'custom food',
      ],
      'Nutrition > Food search: type in English or Manglish, or scan a barcode. Tap a food, set the amount and log it.',
    ),
    _Place(
      CoachPlace.yourDiet,
      [
        'your diet',
        'diet plan',
        'meal plan',
        'my diet',
        'create diet',
        'make a diet',
      ],
      'Nutrition > Your diet: answer a few questions for a meal plan that fits your goal and food type, with swaps.',
    ),
    _Place(
      CoachPlace.calculator,
      [
        'calculator',
        'calorie calculator',
        'change goal',
        'change my goal',
        'calorie target',
        'my target',
        'maintenance calories',
        'tdee',
        'bmr',
        'pace',
        'activity level',
      ],
      'Nutrition > Calculator: your daily target, protein, carbs and fat. Change goal, pace or activity and tap Use this target.',
    ),
    _Place(
      CoachPlace.workoutsPlan,
      [
        'workout plan',
        'workouts',
        'routine',
        'routines',
        'split',
        'start workout',
        'start a workout',
        'weekly plan',
      ],
      'Workouts > Plan: your routines and Mon to Sun split. The round Start button starts a workout.',
    ),
    _Place(
      CoachPlace.exercises,
      ['exercise library', 'exercises', 'exercise list', 'find exercise'],
      'Workouts > Exercises: every exercise with a demo and steps. Search by name or muscle.',
    ),
    _Place(CoachPlace.workoutHistory, [
      'workout history',
      'past workouts',
      'old workouts',
      'previous workouts',
    ], 'Workouts > History: every finished workout, day by day.'),
    _Place(
      CoachPlace.progress,
      [
        'progress',
        'charts',
        'graph',
        'weight chart',
        'weight graph',
        'personal records',
        'prs',
        'training volume',
      ],
      'Profile > Progress: weight trend, steps, calories, training volume and personal records.',
    ),
    _Place(
      CoachPlace.recomp,
      [
        'recomp',
        'body fat',
        'measurements',
        'waist',
        'progress photos',
        'photos',
        'body composition',
      ],
      'Profile > Recomp: body fat estimate, measurements, progress photos and a body-composition goal.',
    ),
    _Place(
      CoachPlace.settings,
      [
        'settings',
        'dark mode',
        'dark theme',
        'theme',
        'units',
        'kg or lb',
        'metric',
        'reminders',
        'notifications',
        'water reminder',
        'step goal',
        'health connect',
        'watch',
        'bluetooth',
        'account',
        'backup',
        'sign in',
        'sign out',
        'log out',
        'delete account',
        'delete all data',
        'export',
        'food type',
        'veg or non veg',
        'vegetarian setting',
        'cuisine',
        'haptic',
      ],
      'Profile > Settings: display and units, food type, account and backup, goals, reminders, watch and Health Connect, cycle tracking and your data.',
    ),
    _Place(
      CoachPlace.guide,
      [
        'guide',
        'user guide',
        'how to use the app',
        'how to use fit one',
        'how does the app work',
        'help me use',
        'tutorial',
        'instructions',
      ],
      'Profile > Guide: how each part of the app works and what every setting does. The app tour is at the top.',
    ),
    _Place(
      CoachPlace.editProfile,
      [
        'edit profile',
        'my profile',
        'change my name',
        'change name',
        'change height',
        'change weight',
        'change age',
        'date of birth',
        'birthday',
        'profile photo',
        'profile picture',
      ],
      'Edit profile (the pencil on Profile): name, photo, date of birth, height, weight, goal and activity.',
    ),
    _Place(
      CoachPlace.learn,
      ['learn', 'articles', 'tips', 'kerala plate', 'protein guide'],
      'Learn: short guides on protein, warm-ups, the Kerala plate and daily tips.',
    ),
    _Place(
      CoachPlace.tour,
      ['app tour', 'tour', 'walkthrough', 'show me around'],
      'The app tour walks you through Today, Nutrition, Workouts and Profile in about 30 seconds.',
    ),
    _Place(
      CoachPlace.cycle,
      ['cycle tracker', 'period tracker', 'cycle tab', 'menstrual cycle page'],
      'The Cycle tab (or Settings > Menstrual cycle): your phase, predictions, calendar and logging.',
    ),
    _Place(CoachPlace.reliefHub, [
      'relief hub',
      'pain relief hub',
    ], 'Relief hub: foods, gentle moves and tips for period days.'),
    _Place(CoachPlace.today, [
      'today page',
      'home page',
      'home screen',
      'main page',
      'dashboard',
    ], 'Today: your rings, calories, water, steps and Kai.'),
  ];

  static final _intent = RegExp(
    r'\b(open|go to|goto|take me|show me|where|find|navigate|page|screen|tab|section|'
    r'how (do|can|to) (i )?(see|find|open|change|set|edit|turn|switch|use|check|start|delete|add|log))\b',
  );

  /// The place a question names, or null.
  static CoachPlace? placeFor(String q) {
    final s = ' ${q.toLowerCase()} ';
    _Place? best;
    var len = 0;
    for (final p in _places) {
      for (final k in p.keywords) {
        if (k.length > len &&
            RegExp('(^|[^a-z])${RegExp.escape(k)}([^a-z]|\$)').hasMatch(s)) {
          best = p;
          len = k.length;
        }
      }
    }
    return best?.place;
  }

  static String describe(CoachPlace p) =>
      _places.firstWhere((x) => x.place == p).text;

  /// Clear navigation ("open settings", "go to the guide", "where is the
  /// calculator"): checked before Kai's other skills.
  static final _strongIntent = RegExp(
    r'\b(open|go to|goto|take me|navigate|where (is|are|can i find|do i find))\b',
  );

  /// [navigate] only for clear navigation words, so "show me chest
  /// exercises" still lists exercises.
  static CoachReply? navigateFirst(String q, CoachData d) =>
      _strongIntent.hasMatch(q) ? navigate(q, d) : null;

  /// "Where is the calculator?", "open settings", "how do I change my
  /// goal": where it is and a button to it.
  static CoachReply? navigate(String q, CoachData d) {
    if (!_intent.hasMatch(q)) return null;
    final place = placeFor(q);
    if (place == null) return null;
    final extra = switch (place) {
      CoachPlace.dailySummary => [
        action(CoachPlace.balanceWeek, 'See this week'),
        action(CoachPlace.balanceMonth, 'See this month'),
      ],
      CoachPlace.guide => [action(CoachPlace.tour, 'Take the app tour')],
      _ => const <CoachAction>[],
    };
    return CoachReply(
      describe(place),
      title: place.label,
      actions: [action(place), ...extra],
      followUps: const ['Am I in a deficit this week?', 'Where is the guide?'],
    );
  }

  static final _balanceWords = RegExp(
    r'deficit|surplus|calorie balance|energy balance|calories in and out|'
    r'net calories|calories? (left over|over or under)|'
    r'how much (did|have) i (lost|lose|burn|burnt|burned)|am i (in|on) (a )?(deficit|surplus)|'
    r'eating (too much|too little|enough) for my goal',
  );

  /// "Am I in a deficit?", "my surplus this month": the numbers from the
  /// Daily summary, with buttons to the day, week and month views.
  static CoachReply? balance(String q, CoachData d) {
    if (!_balanceWords.hasMatch(q)) return null;
    final n = CoachFormat.n;
    String signed(double v) => EnergyBalance.signed(v, (x) => n(x));
    final plan = d.plannedDaily;
    final planText = plan == 0
        ? 'your plan is to stay about even'
        : 'your plan is ${signed(plan.toDouble())} a day';
    final today = d.energyToday;
    final week = d.energyWeek;
    final month = d.energyMonth;
    final wantsMonth = q.contains('month');
    final lines = <String>[];
    if (today != null && today.foodLogged && !wantsMonth) {
      lines.add(
        'Today so far: ${signed(today.balanceKcal)} '
        '(eaten ${n(today.eatenKcal)}, burned ${n(today.burnedKcal)} kcal). '
        'By midnight, if you eat nothing more: ${signed(today.endOfDayBalanceKcal)}.',
      );
    }
    String period(String name, EnergyPeriod p) =>
        '$name: ${signed(p.balanceKcal)} over ${p.trackedDays} '
        '${p.trackedDays == 1 ? 'day' : 'days'} with food logged, about '
        '${EnergyBalance.kgFor(p.balanceKcal).abs().toStringAsFixed(1)} kg '
        '${p.balanceKcal < 0 ? 'lost' : 'gained'}. Average day '
        '${signed(p.averageBalanceKcal)}; $planText.';
    final main = wantsMonth ? month : week;
    if (main != null && main.trackedDays > 0) {
      lines.add(period(wantsMonth ? 'This month' : 'This week', main));
    }
    if (lines.isEmpty) {
      return CoachReply(
        'Log what you eat and I\'ll show your deficit or surplus: eaten minus '
        'burned (your base burn plus walking and workouts), by day, week and '
        'month.',
        title: 'Calorie balance',
        actions: [action(CoachPlace.dailySummary)],
        followUps: const ['What should I eat?'],
      );
    }
    return CoachReply(
      [
        ...lines,
        'Burned = base burn (resting x 1.2) + walking + workouts. Days without '
            'food logged are left out.',
      ].join('\n'),
      title: 'Calorie balance',
      actions: [
        action(CoachPlace.dailySummary, 'Open Daily summary'),
        action(CoachPlace.balanceWeek, 'See this week'),
        action(CoachPlace.balanceMonth, 'See this month'),
      ],
      followUps: const ['What should I eat?', 'Steps today'],
    );
  }
}
