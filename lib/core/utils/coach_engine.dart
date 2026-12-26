import 'dart:math' as math;

import '../models/cycle_models.dart';
import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import 'coach_knowledge.dart';
import 'coach_places.dart';
import 'coach_records.dart';
import 'coach_skills.dart';
import 'everyday_protein.dart';
import 'coach_wellbeing.dart';
import 'cycle_calculator.dart';
import 'diet_compatibility.dart';
import 'energy_balance.dart';
import 'exercise_search.dart';
import 'food_search.dart';
import 'summary_advice.dart';

/// Everything the assistant knows: a snapshot of today's data on this phone.
/// Built by the UI from providers; kept plain so the answers are testable.
class CoachData {
  const CoachData({
    required this.name,
    required this.now,
    required this.goal,
    required this.kcalTarget,
    required this.proteinTarget,
    required this.carbsTarget,
    required this.fatTarget,
    required this.kcalEaten,
    required this.proteinEaten,
    required this.carbsEaten,
    required this.fatEaten,
    required this.foodLogs,
    required this.waterMl,
    required this.waterGoalMl,
    required this.steps,
    required this.stepGoal,
    required this.stepSource,
    required this.activeMinutes,
    required this.burnedKcal,
    this.latestHeartRate,
    this.latestHeartRateAt,
    this.maxHeartRate,
    this.minHeartRate,
    this.restingHeartRate,
    this.sleepMinutes,
    this.workoutsToday = 0,
    this.workoutsThisWeek = 0,
    this.lastWorkoutName,
    this.weightKg,
    this.goalWeightKg,
    this.suggestions = const [],
    this.foodPattern = DietPattern.nonveg,
    this.energyToday,
    this.energyWeek,
    this.energyMonth,
    this.plannedDaily = 0,
    this.foods = const [],
    this.exercises = const [],
    this.sessions = const [],
    this.todayPlanName,
    this.todayPlanCount = 0,
    this.week,
    this.todayAdvice = const [],
    this.weekAdvice = const [],
    this.heightCm,
    this.ageYears,
    this.bmr,
    this.tdee,
    this.paceKgPerWeek,
    this.yesterdayKcal,
    this.yesterdayProtein,
    this.yesterdaySteps,
    this.yesterdayWaterMl,
    this.recentLogs = const {},
    this.weights = const [],
    this.heartRateSeries = const [],
    this.female = false,
    this.cycleSettings,
    this.cycle,
    this.cyclePeriods = const [],
    this.cycleToday,
    this.cycleRelief,
  });

  final String name;
  final DateTime now;
  final GoalType goal;
  final double kcalTarget;
  final double proteinTarget;
  final double carbsTarget;
  final double fatTarget;
  final double kcalEaten;
  final double proteinEaten;
  final double carbsEaten;
  final double fatEaten;
  final List<FoodLogEntry> foodLogs;
  final int waterMl;
  final int waterGoalMl;
  final int steps;
  final int stepGoal;
  final String stepSource;
  final int activeMinutes;
  final int burnedKcal;
  final int? latestHeartRate;
  final DateTime? latestHeartRateAt;
  final int? maxHeartRate;
  final int? minHeartRate;
  final int? restingHeartRate;
  final int? sleepMinutes;
  final int workoutsToday;
  final int workoutsThisWeek;
  final String? lastWorkoutName;
  final double? weightKg;
  final double? goalWeightKg;

  /// High-protein foods that fit what is left today, best first.
  final List<FoodItem> suggestions;

  /// What the person eats (Profile > Settings > Food type): Kai only
  /// suggests foods that fit.
  final DietPattern foodPattern;

  /// The calorie balance from the Daily summary: today so far, this week
  /// and this month (null in older tests).
  final EnergyDay? energyToday;
  final EnergyPeriod? energyWeek;
  final EnergyPeriod? energyMonth;

  /// The goal's daily deficit (negative) or surplus.
  final int plannedDaily;

  /// The food list, for "calories in puttu" questions.
  final List<FoodItem> foods;

  /// The exercise library, for "how to do a lat pulldown" questions.
  final List<Exercise> exercises;

  /// Finished workouts with at least one set done, oldest first.
  final List<WorkoutSession> sessions;

  /// Today's planned workout from the week plan, if any.
  final String? todayPlanName;
  final int todayPlanCount;

  /// The last 7 days, and what to improve today and this week.
  final WeekTotals? week;
  final List<Advice> todayAdvice;
  final List<Advice> weekAdvice;

  final double? heightCm;
  final int? ageYears;
  final double? bmr;
  final double? tdee;

  /// Planned change per week (negative to lose), from the goal pace.
  final double? paceKgPerWeek;

  final double? yesterdayKcal;
  final double? yesterdayProtein;
  final int? yesterdaySteps;
  final int? yesterdayWaterMl;

  /// Food logs of the last 7 days (today included), by date key.
  final Map<String, List<FoodLogEntry>> recentLogs;

  /// Weigh-ins, oldest first.
  final List<WeightEntry> weights;

  /// Today's heart-rate readings (time, bpm), from the watch.
  final List<(DateTime, int)> heartRateSeries;

  /// Period questions: the user's sex, cycle settings and today's status
  /// (null until tracking is on with a period logged), past periods,
  /// today's log and the relief guide (null while it loads).
  final bool female;
  final CycleSettings? cycleSettings;
  final CycleStatus? cycle;
  final List<CyclePeriodRange> cyclePeriods;
  final CycleDailyLog? cycleToday;
  final CycleRelief? cycleRelief;
}

/// Something the person can do straight from an answer.
enum CoachActionKind {
  logWater,
  logFood,
  logWeight,
  undoFood,
  openFood,
  openWorkouts,
  openProgress,
  openCycle,
  openReliefHub,

  /// Opens any page ([CoachAction.place]).
  openPlace,
}

class CoachAction {
  const CoachAction(
    this.kind,
    this.label, {
    this.amountMl,
    this.foodId,
    this.servings,
    this.meal,
    this.weightKg,
    this.logId,
    this.place,
  });

  final CoachActionKind kind;
  final String label;
  final int? amountMl;
  final String? foodId;

  /// With [servings] the food is logged in one tap (to [meal]); without,
  /// the log sheet opens to pick the amount.
  final double? servings;
  final MealSlot? meal;
  final double? weightKg;

  /// The food log entry an Undo removes.
  final String? logId;

  /// The page [CoachActionKind.openPlace] opens.
  final CoachPlace? place;
}

/// A number shown as a small tile in an answer.
class CoachStat {
  const CoachStat(this.label, this.value);

  final String label;
  final String value;
}

class CoachReply {
  const CoachReply(
    this.text, {
    this.followUps = const [],
    this.title,
    this.stats = const [],
    this.actions = const [],
    this.topic,
    this.foodId,
    this.exerciseId,
  });

  final String text;

  /// What this answer was about, so the next question can follow on
  /// ("and yesterday?", "is it healthy?", "what about chapati?").
  final CoachTopic? topic;
  final String? foodId;
  final String? exerciseId;

  CoachReply about({CoachTopic? topic, String? foodId, String? exerciseId}) =>
      CoachReply(
        text,
        followUps: followUps,
        title: title,
        stats: stats,
        actions: actions,
        topic: topic ?? this.topic,
        foodId: foodId ?? this.foodId,
        exerciseId: exerciseId ?? this.exerciseId,
      );

  /// Questions offered as chips under the answer.
  final List<String> followUps;

  /// Short heading shown in bold above the text.
  final String? title;
  final List<CoachStat> stats;
  final List<CoachAction> actions;
}

enum CoachTopic {
  summary,
  calories,
  protein,
  carbs,
  fat,
  fattiest,
  biggestMeal,
  lacking,
  over,
  steps,
  water,
  heart,
  sleep,
  workout,
  weight,
  suggest,
  help,
  week,
  yesterday,
  improve,
  trainToday,
  lastWorkout,
  records,
  body,
  goal,
  thanks,
  motivate,
  greeting,
  smallTalk,
  food,
  exercise,
  fact,
}

/// A small on-device assistant: understands everyday questions (English and
/// a little Manglish) about today's data and answers from it. No internet,
/// nothing leaves the phone, no invented numbers.
abstract final class CoachEngine {
  static const starterQuestions = [
    'Today\'s summary',
    'What should I improve?',
    'What should I eat?',
    'What should I train today?',
    'This week',
    'Calories in 2 chapati',
    'Log 2 eggs for breakfast',
    'Puttu vs appam',
    'High protein veg foods',
    'Plan my next meal',
    'What did I eat yesterday?',
    'Biceps exercises with dumbbells',
    'Alternative to bench press',
    'Calories burned in 30 min walking',
    'Burn off a porotta',
    '1RM 80 kg x 5',
    'My weight trend',
    'How to do a lat pulldown',
    'My BMI and calories',
    'How much water?',
  ];

  /// Topic cards on the welcome screen: (label, question).
  static const topics = <(String, String)>[
    ('Today', 'Today\'s summary'),
    ('Improve', 'What should I improve?'),
    ('Food', 'What should I eat?'),
    ('Workout', 'What should I train today?'),
    ('Week', 'This week'),
    ('Body', 'My BMI and calories'),
  ];

  static const List<(CoachTopic, List<String>)> _keywords = [
    (CoachTopic.thanks, ['thank', 'thanks', 'nandi', 'great job', 'awesome']),
    (
      CoachTopic.motivate,
      [
        'motivat',
        'lazy',
        'tired',
        "don't feel",
        'dont feel',
        'give up',
        'mood',
      ],
    ),
    (
      CoachTopic.trainToday,
      [
        'what should i train',
        'train today',
        'which muscle',
        'what workout',
        'workout today',
        'what to train',
        'today workout',
      ],
    ),
    (
      CoachTopic.lastWorkout,
      [
        'last workout',
        'previous workout',
        'last session',
        'last time i trained',
      ],
    ),
    (
      CoachTopic.records,
      [
        'record',
        ' pr ',
        ' prs ',
        ' pr?',
        'personal best',
        'best lift',
        'heaviest lift',
        'strongest',
      ],
    ),
    (
      CoachTopic.body,
      ['bmi', 'bmr', 'tdee', 'maintenance', 'metabolism', 'my calories'],
    ),
    (
      CoachTopic.goal,
      ['how long', 'reach my goal', 'weeks to', 'when will i', 'goal progress'],
    ),
    (
      CoachTopic.week,
      ['this week', 'weekly', 'last 7 days', 'week summary', 'my week'],
    ),
    (CoachTopic.yesterday, ['yesterday', 'innale']),
    (
      CoachTopic.improve,
      [
        'improve',
        'advice',
        'better today',
        'tips',
        'what should i do',
        'fix',
        'on track',
      ],
    ),
    (CoachTopic.fattiest, ['fattiest', 'most fat', 'oily', 'fatty', 'greasy']),
    (
      CoachTopic.biggestMeal,
      [
        'biggest meal',
        'heaviest',
        'most calorie',
        'largest meal',
        'highest calorie',
      ],
    ),
    (
      CoachTopic.suggest,
      [
        'what should i eat',
        'suggest',
        'what to eat',
        'next meal',
        'idea',
        'enthu kazhikkam',
        'enth kazhikkanam',
        'recommend',
      ],
    ),
    (
      CoachTopic.lacking,
      [
        'short',
        'lacking',
        'deficient',
        'deficien',
        'missing',
        'low on',
        'not enough',
        'kuravu',
        'kuravanu',
        'need more',
      ],
    ),
    (
      CoachTopic.over,
      ['overdo', 'over ', 'too much', 'exceed', 'kooduthal', 'excess', 'over?'],
    ),
    (CoachTopic.heart, ['heart', 'bpm', 'pulse', 'hr ']),
    (CoachTopic.sleep, ['sleep', 'slept', 'urakkam', 'urangi']),
    (CoachTopic.water, ['water', 'vellam', 'drink', 'hydrat']),
    (CoachTopic.steps, ['step', 'walk', 'nadann', 'nadakk', 'km']),
    (CoachTopic.workout, ['workout', 'exercise', 'gym', 'train', 'lift']),
    (CoachTopic.weight, ['weight', 'kilo', 'goal weight', 'bhaaram']),
    (CoachTopic.protein, ['protein', 'protien']),
    (CoachTopic.carbs, ['carb', 'rice', 'sugar']),
    (CoachTopic.fat, ['fat']),
    (CoachTopic.calories, ['calorie', 'kcal', 'eat', 'food', 'kazhich']),
    (
      CoachTopic.summary,
      [
        'summary',
        'how am i',
        'today',
        'status',
        'overview',
        'ennu',
        'report',
        'progress',
      ],
    ),
    (CoachTopic.help, ['help', 'what can you']),
  ];

  /// Which topic a free-text question is about.
  static CoachTopic topicOf(String question) {
    final q = ' ${question.toLowerCase().trim()} ';
    for (final (topic, words) in _keywords) {
      if (words.any(q.contains)) return topic;
    }
    return CoachTopic.help;
  }

  /// Answers a free-text question: actions and lookups first (log water,
  /// calories in a food, how to do an exercise, fitness facts, app help),
  /// then today's data.
  static CoachReply answer(
    String question,
    CoachData d, {
    CoachReply? previous,
  }) {
    final q = CoachLanguage.normalize(question);
    if (previous != null) {
      final follow = _followUp(q, previous, d);
      if (follow != null) return follow;
    }
    final chat = _smallTalk(q, d);
    if (chat != null) return chat;
    return _answer(q, q, d);
  }

  /// The skills, most specific first. The first that understands the
  /// question answers it.
  static CoachReply? _skill(String q, CoachData d) =>
      CoachCycle.answer(q, d) ??
      CoachBedtime.answer(q, d) ??
      CoachPlaces.balance(q, d) ??
      CoachPlaces.navigateFirst(q, d) ??
      CoachRecords.workoutLog(q, d) ??
      CoachRecords.muscles(q, d) ??
      CoachRecords.heart(q, d) ??
      CoachRecords.burnedToday(q, d) ??
      CoachRecords.lastMeal(q, d) ??
      CoachRecords.fibre(q, d) ??
      CoachRecords.distance(q, d) ??
      CoachRecords.macros(q, d) ??
      CoachRecords.idealWeight(q, d) ??
      CoachSkills.logWeight(q, d) ??
      CoachSkills.oneRepMax(q) ??
      CoachSkills.convert(q) ??
      CoachSkills.bmiFor(q) ??
      CoachSkills.burn(q, d) ??
      CoachSkills.mealPlan(q, d) ??
      CoachSkills.foodHistory(q, d) ??
      CoachSkills.weightTrend(q, d) ??
      CoachSkills.alternatives(q, d) ??
      CoachSkills.exerciseHistory(q, d) ??
      CoachSkills.exerciseFinder(q, d) ??
      CoachSkills.compareFoods(q, d) ??
      CoachSkills.findFoods(q, d) ??
      CoachSkills.logFood(q, d);

  /// Two questions in one ("calories and protein", "steps and water"):
  /// both answers, one after the other.
  static CoachReply? _several(String q, CoachData d) {
    if (!RegExp(r' and | & |, ').hasMatch(q)) return null;
    final parts = q
        .split(RegExp(r' and | & |, '))
        .map((p) => p.trim())
        .where((p) => p.length > 2)
        .toList();
    if (parts.length < 2 || parts.length > 4) return null;
    final topics = <CoachTopic>[];
    for (final p in parts) {
      final t = topicOf(p);
      if (t == CoachTopic.help || topics.contains(t)) return null;
      topics.add(t);
    }
    final replies = [for (final t in topics) reply(t, d)];
    return CoachReply(
      [
        for (final r in replies)
          r.title == null ? r.text : '${r.title}\n${r.text}',
      ].join('\n\n'),
      topic: topics.first,
      stats: [for (final r in replies) ...r.stats].take(4).toList(),
      actions: [for (final r in replies) ...r.actions].take(3).toList(),
      followUps: <String>{for (final r in replies) ...r.followUps}
          .take(3)
          .toList(),
    );
  }

  /// Not understood: the closest questions it can answer, as chips.
  static CoachReply _didYouMean(String q, CoachData d) {
    final guesses = CoachSkills.closest(q, [
      ...starterQuestions,
      for (final f in CoachKnowledge.facts) f.title,
      'Steps today',
      'Protein today',
      'Water today',
      'Sleep last night',
      'Last workout',
      'My best lifts',
      'How long to my goal?',
    ]);
    if (guesses.isEmpty) return reply(CoachTopic.help, d);
    return CoachReply(
      'I did not quite get that. Did you mean one of these? You can also ask '
      '"what can you do".',
      title: 'Not sure',
      topic: CoachTopic.help,
      followUps: guesses,
    );
  }

  static final _greetingRe = RegExp(
    r'^(hi+|hello+|hey+|hai+|helo|yo|hola|namaskaram|namaste|'
    r'good (morning|afternoon|evening)|gm)\b',
  );

  /// Greetings and small talk, answered like a person would.
  static CoachReply? _smallTalk(String q, CoachData d) {
    final words = q.split(RegExp(r'\s+')).length;
    final name = d.name.isEmpty ? '' : ', ${d.name}';
    if (_greetingRe.hasMatch(q) && words <= 4) {
      final h = d.now.hour;
      final part = h < 12
          ? 'Good morning'
          : h < 17
          ? 'Good afternoon'
          : 'Good evening';
      final kcalLeft = (d.kcalTarget - d.kcalEaten).round();
      final status = d.kcalEaten == 0 && d.steps < 500
          ? 'A fresh day: nothing logged yet. Start with a glass of water?'
          : 'So far: ${_n(d.kcalEaten)} kcal eaten '
                '(${kcalLeft >= 0 ? '${_n(kcalLeft)} left' : '${_n(-kcalLeft)} over'}), '
                '${_n(d.steps)} steps and ${_n(d.waterMl)} ml water.';
      const openers = [
        'How can I help today?',
        'What shall we look at?',
        'Ready when you are.',
      ];
      return CoachReply(
        '$part$name! 👋 I\'m Kai, your Fit One coach. $status '
        '${openers[d.now.minute % openers.length]}',
        topic: CoachTopic.greeting,
        followUps: const [
          'Today\'s summary',
          'What should I eat?',
          'What should I train today?',
        ],
      );
    }
    if (RegExp(r'^(how are you|how r u|how are u|sugamano|sukhamano)')
        .hasMatch(q)) {
      return CoachReply(
        'Fully charged and ready to lift 🔋💪 How are you feeling today$name? '
        'If you are tired, I can suggest something light.',
        topic: CoachTopic.smallTalk,
        followUps: const ['I feel tired', 'Today\'s summary'],
      );
    }
    if (RegExp(
      r'(who are you|what are you|your name|who is kai|are you (an? )?(ai|bot|robot|human|real))',
    ).hasMatch(q)) {
      return const CoachReply(
        'I\'m Kai, your Fit One coach. "Kai" means hand in Malayalam: I\'m '
        'your helping hand for food, workouts and your daily numbers. I run '
        'on this phone and answer from your own data, so I work offline and '
        'nothing leaves the phone. I\'m not a doctor, though.',
        title: 'Hi, I\'m Kai 👋',
        topic: CoachTopic.smallTalk,
        followUps: [
          'What can you do?',
          'Today\'s summary',
          'What should I eat?',
        ],
      );
    }
    if (RegExp(r'what can you do').hasMatch(q)) {
      return reply(CoachTopic.help, d);
    }
    if (RegExp(r'^(bye|good ?night|see you|gn|ok bye|later)\b').hasMatch(q)) {
      return CoachReply(
        d.now.hour >= 20 ||
                d.now.hour < 4 ||
                RegExp(r'^(good ?night|gn)\b').hasMatch(q)
            ? 'Good night$name! 😴 Aim for 7 to 9 hours; muscles grow while you sleep.'
            : 'See you$name! 👋 I am here whenever you need me.',
        topic: CoachTopic.smallTalk,
      );
    }
    if (RegExp(r'^(ok|okay|k|cool|nice|great|super|good|fine|hmm+|alright)$')
        .hasMatch(q)) {
      return CoachReply(
        '👍 Anything else? I can check your day, find a food, or plan a workout.',
        topic: CoachTopic.smallTalk,
        followUps: const ['What should I improve?', 'Calories in puttu'],
      );
    }
    return null;
  }

  /// Follow-up questions that lean on the previous answer.
  static CoachReply? _followUp(String q, CoachReply prev, CoachData d) {
    final about = RegExp(
      r'^(what about|how about|and|also|then|ok and)\s+(.+?)\??$',
    ).firstMatch(q);
    final it = RegExp(r'\b(it|that|this)\b').hasMatch(q);

    // "log it" / "add it" after a food.
    if (prev.foodId != null &&
        it &&
        RegExp(r'\b(log|add|eat|ate|had)\b').hasMatch(q)) {
      final food = d.foods.where((f) => f.id == prev.foodId).firstOrNull;
      if (food != null) {
        return CoachReply(
          'Tap to log ${food.name} (${food.servingLabel}); you can change the '
          'amount, meal and day there.',
          title: 'Log ${_short(food.name)}',
          actions: [
            CoachAction(
              CoachActionKind.logFood,
              'Log ${_short(food.name)}',
              foodId: food.id,
            ),
          ],
          foodId: food.id,
          topic: CoachTopic.food,
        );
      }
    }
    // "is it healthy" / "protein in it" after a food.
    if (prev.foodId != null && it) {
      final food = d.foods.where((f) => f.id == prev.foodId).firstOrNull;
      if (food != null) return _foodReply(food.name, d);
    }
    // "how do I do it" / "show the steps" after an exercise.
    if (prev.exerciseId != null && (it || q.contains('steps'))) {
      final ex = d.exercises.where((e) => e.id == prev.exerciseId).firstOrNull;
      if (ex != null) return _exerciseReply(ex.name, d);
    }
    if (about != null) {
      final rest = about.group(2)!.trim();
      // Time words carry the last topic to another day.
      if (RegExp(r'^(yesterday|innale)').hasMatch(rest)) {
        return reply(CoachTopic.yesterday, d);
      }
      if (RegExp(r'^(this week|the week|week)').hasMatch(rest)) {
        return reply(CoachTopic.week, d);
      }
      if (prev.topic == CoachTopic.food || prev.foodId != null) {
        final r = _foodReply(rest, d);
        if (r != null) return r;
      }
      if (prev.topic == CoachTopic.exercise || prev.exerciseId != null) {
        final r = _exerciseReply(rest, d);
        if (r != null) return r;
      }
      return _answer(rest, rest, d);
    }
    if (RegExp(r'^(yesterday|innale)\??$').hasMatch(q)) {
      return reply(CoachTopic.yesterday, d);
    }
    if (RegExp(r'^(more|tell me more|go on|why|explain|details?)\??$')
        .hasMatch(q)) {
      final next = switch (prev.topic) {
        CoachTopic.summary || CoachTopic.greeting => CoachTopic.improve,
        CoachTopic.improve || CoachTopic.lacking => CoachTopic.week,
        CoachTopic.food || CoachTopic.calories => CoachTopic.suggest,
        CoachTopic.exercise || CoachTopic.workout => CoachTopic.trainToday,
        CoachTopic.body => CoachTopic.goal,
        _ => null,
      };
      if (next != null) return reply(next, d);
    }
    return null;
  }

  static CoachReply _answer(String q, String question, CoachData d) {
    final water = waterToLog(q);
    if (water != null) {
      return CoachReply(
        'Log ${_n(water)} ml of water? You are at ${_n(d.waterMl)} of '
        '${_n(d.waterGoalMl)} ml.',
        title: 'Log water',
        actions: [
          CoachAction(
            CoachActionKind.logWater,
            'Log ${_n(water)} ml',
            amountMl: water,
          ),
        ],
        followUps: const ['How much water?'],
      );
    }
    final skill = _skill(q, d);
    if (skill != null) return skill;
    final help = CoachKnowledge.find(q, CoachKnowledge.appHelp);
    if (help != null && _asksHow(q)) {
      // With a button to the page it talks about.
      final place = CoachPlaces.placeFor(help.title) ?? CoachPlaces.placeFor(q);
      return CoachReply(
        help.text,
        title: help.title,
        followUps: help.followUps,
        actions: [if (place != null) CoachPlaces.action(place)],
      );
    }
    // "Show me the guide", "how do I change my goal": where it is, with a
    // button to it.
    final nav = CoachPlaces.navigate(q, d);
    if (nav != null) return nav;
    final exercise = _exerciseQuery(q);
    if (exercise != null && d.exercises.isNotEmpty) {
      final r = _exerciseReply(exercise, d);
      if (r != null) return r;
    }
    final food = _foodQuery(q);
    if (food != null && d.foods.isNotEmpty) {
      final r = CoachSkills.foodAmount(food, d) ?? _foodReply(food, d);
      if (r != null) return r;
    }
    final fact = CoachKnowledge.find(q, CoachKnowledge.facts);
    if (fact != null) {
      return CoachReply(
        '${fact.text}\n\nGeneral guidance, not medical advice.',
        title: fact.title,
        followUps: fact.followUps,
        topic: CoachTopic.fact,
      );
    }
    if (help != null) {
      return CoachReply(
        help.text,
        title: help.title,
        followUps: help.followUps,
      );
    }
    final several = _several(q, d);
    if (several != null) return several;
    final topic = topicOf(question);
    if (topic == CoachTopic.help &&
        !RegExp(r'\b(help|what can you)\b').hasMatch(q)) {
      return _didYouMean(q, d);
    }
    return reply(topic, d);
  }

  static bool _asksHow(String q) =>
      q.contains('how') || q.contains('where') || q.contains('can i');

  /// Millilitres in "add 500 ml water", "drank 2 glasses", "log 1 litre".
  static int? waterToLog(String q) {
    if (!RegExp(r'\b(add|log|drank|drink|had|put)\b').hasMatch(q)) return null;
    final m = RegExp(
      r'(\d+(?:\.\d+)?)\s*(ml|l\b|litres?|liters?|glass(?:es)?|cups?|bottles?)',
    ).firstMatch(q);
    if (m == null) return null;
    if (!q.contains('water') &&
        !q.contains('vellam') &&
        !RegExp(r'glass|bottle').hasMatch(q)) {
      return null;
    }
    final n = double.parse(m.group(1)!);
    final unit = m.group(2)!;
    final ml = switch (unit) {
      'ml' => n,
      _ when unit.startsWith('l') => n * 1000,
      _ when unit.startsWith('glass') || unit.startsWith('cup') => n * 250,
      _ => n * 1000,
    }.round();
    return ml > 0 && ml <= 3000 ? ml : null;
  }

  static final _exercisePrefix = RegExp(
    r'^(how (do i|to|should i) (do|perform|use)|how to|form (for|of)|'
    r'technique (for|of)|what muscles? (does|do)|which muscles? (does|do)|'
    r'how do you do|explain)\s+(an? |the )?',
  );

  /// The exercise named in "how to do a lat pulldown", or null.
  static String? _exerciseQuery(String q) {
    final m = _exercisePrefix.firstMatch(q);
    if (m == null) return null;
    final rest = q
        .substring(m.end)
        .replaceAll(RegExp(r'\b(work|properly|correctly|exercise)\b|\?'), '')
        .trim();
    return rest.length < 3 ? null : rest;
  }

  static CoachReply? _exerciseReply(String name, CoachData d) {
    final e = CoachSkills.findExercise(name, d);
    if (e == null) return null;
    final hits =
        ExerciseSearch.filter(d.exercises, name)
            .where((x) => x.id != e.id && x.muscleGroup == e.muscleGroup)
            .take(20)
            .toList()
          ..sort(
            (a, b) =>
                CoachSkills.familiarity(a)
                    .compareTo(CoachSkills.familiarity(b)),
          );
    // The first sentence of each step: enough to do it, short to read.
    final steps = e.instructions
        .where((s) => !s.startsWith('From wger'))
        .take(4)
        .map((s) {
          final cut = RegExp(r'^(.{30,}?[.!])\s').firstMatch(s);
          return cut == null ? s : cut.group(1)!;
        });
    return CoachReply(
      [
        for (final (i, st) in steps.indexed) '${i + 1}. $st',
        'Start with ${e.defaultSets} sets of ${e.defaultReps}, rest '
            '${e.restSeconds} s.',
      ].join('\n'),
      title: e.name,
      topic: CoachTopic.exercise,
      exerciseId: e.id,
      stats: [
        CoachStat('Muscle', e.muscleGroup.label),
        CoachStat('Equipment', e.equipment),
        CoachStat('Level', e.difficulty.label),
      ],
      actions: const [
        CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
      ],
      followUps: [
        if (hits.isNotEmpty) 'How to do ${hits.first.name}',
        'What should I train today?',
      ],
    );
  }

  static final _foodPatterns = [
    RegExp(
      r'(?:how many |how much )?(?:calories|kcal|protein|carbs?|fat|nutrition)'
      r'\s+(?:is |are )?(?:in|of|for)\s+(?:an? |one |the )?(.+)',
    ),
    RegExp(r'is (.+?) (?:healthy|good for me|ok to eat|fattening)'),
    RegExp(r'^(.+?) (?:calories|kcal|nutrition|protein)\??$'),
  ];

  /// The food in "calories in puttu", "is porotta healthy", "egg protein".
  static String? _foodQuery(String q) {
    for (final p in _foodPatterns) {
      final m = p.firstMatch(q);
      if (m != null) {
        final f = m.group(1)!.replaceAll(RegExp(r'[?.!]'), '').trim();
        if (f.length >= 2 && f != 'today' && !f.startsWith('my ')) return f;
      }
    }
    return null;
  }

  static CoachReply? _foodReply(String name, CoachData d) {
    final f = CoachSkills.findFood(name, d);
    if (f == null) return null;
    final hits = searchFoods(
      foods: d.foods,
      query: name,
    ).where((h) => h.food.id != f.id).toList();
    final kcalLeft = d.kcalTarget - d.kcalEaten;
    final perKcalProtein = f.calories <= 0 ? 0 : f.proteinG * 100 / f.calories;
    final notes = <String>[
      if (f.calories <= kcalLeft)
        'It fits today: you have ${_n(kcalLeft)} kcal left.'
      else
        'It is more than the ${_n(math.max(0, kcalLeft))} kcal you have left today.',
      if (perKcalProtein >= 8)
        'High in protein for its calories.'
      else if (f.fatG * 9 > f.calories * 0.45)
        'Most of its calories come from fat; a smaller portion or less oil helps.',
      if (f.supportsOilLevel)
        'Oil level changes it: light oil saves about 40 kcal a teaspoon.',
    ];
    return CoachReply(
      '${f.servingLabel}: ${_n(f.calories)} kcal.\n${notes.join(' ')}',
      title: f.name,
      topic: CoachTopic.food,
      foodId: f.id,
      stats: [
        CoachStat('kcal', _n(f.calories)),
        CoachStat('Protein', '${_n(f.proteinG)} g'),
        CoachStat('Carbs', '${_n(f.carbsG)} g'),
        CoachStat('Fat', '${_n(f.fatG)} g'),
      ],
      actions: [
        CoachAction(
          CoachActionKind.logFood,
          'Log ${_short(f.name)}',
          foodId: f.id,
        ),
      ],
      followUps: [
        if (hits.isNotEmpty) 'Calories in ${_short(hits.first.food.name)}',
        'What should I eat?',
      ],
    );
  }

  static String _short(String name) => name.split(',').first.split(' (').first;

  static String _n(num v) {
    final r = v.round();
    final s = r.abs().toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return '${r < 0 ? '-' : ''}$out';
  }

  static String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// Nutrients below 85% of target, worst first, as (name, short by, unit).
  static List<(String, double, String)> _lacking(CoachData d) {
    final list = <(String, double, String, double)>[
      if (d.proteinTarget > 0 && d.proteinEaten < d.proteinTarget * 0.85)
        (
          'protein',
          d.proteinTarget - d.proteinEaten,
          'g',
          d.proteinEaten / d.proteinTarget,
        ),
      if (d.carbsTarget > 0 && d.carbsEaten < d.carbsTarget * 0.85)
        (
          'carbs',
          d.carbsTarget - d.carbsEaten,
          'g',
          d.carbsEaten / d.carbsTarget,
        ),
      if (d.fatTarget > 0 && d.fatEaten < d.fatTarget * 0.85)
        ('fat', d.fatTarget - d.fatEaten, 'g', d.fatEaten / d.fatTarget),
      if (d.waterGoalMl > 0 && d.waterMl < d.waterGoalMl * 0.85)
        (
          'water',
          (d.waterGoalMl - d.waterMl).toDouble(),
          'ml',
          d.waterMl / d.waterGoalMl,
        ),
      if (d.stepGoal > 0 && d.steps < d.stepGoal * 0.85)
        ('steps', (d.stepGoal - d.steps).toDouble(), '', d.steps / d.stepGoal),
    ]..sort((a, b) => a.$4.compareTo(b.$4));
    return [for (final x in list) (x.$1, x.$2, x.$3)];
  }

  /// Nutrients more than 10% above target, as (name, over by, unit).
  static List<(String, double, String)> _over(CoachData d) => [
    if (d.kcalTarget > 0 && d.kcalEaten > d.kcalTarget * 1.05)
      ('calories', d.kcalEaten - d.kcalTarget, 'kcal'),
    if (d.fatTarget > 0 && d.fatEaten > d.fatTarget * 1.1)
      ('fat', d.fatEaten - d.fatTarget, 'g'),
    if (d.carbsTarget > 0 && d.carbsEaten > d.carbsTarget * 1.1)
      ('carbs', d.carbsEaten - d.carbsTarget, 'g'),
  ];

  static Map<MealSlot, (double kcal, double fat)> _byMeal(CoachData d) {
    final m = <MealSlot, (double, double)>{};
    for (final e in d.foodLogs) {
      final cur = m[e.mealSlot] ?? (0, 0);
      m[e.mealSlot] = (cur.$1 + e.calories, cur.$2 + e.fatG);
    }
    return m;
  }

  static CoachReply reply(CoachTopic topic, CoachData d) =>
      _reply(topic, d).about(topic: topic);

  static CoachReply _reply(CoachTopic topic, CoachData d) {
    final kcalLeft = d.kcalTarget - d.kcalEaten;
    switch (topic) {
      case CoachTopic.summary:
        final lines = <String>[
          'Here is your day so far, ${d.name}:',
          '• Food: ${_n(d.kcalEaten)} of ${_n(d.kcalTarget)} kcal '
              '(${kcalLeft >= 0 ? '${_n(kcalLeft)} left' : '${_n(-kcalLeft)} over'}).',
          '• Protein: ${_n(d.proteinEaten)} of ${_n(d.proteinTarget)} g.',
          '• Water: ${_n(d.waterMl)} of ${_n(d.waterGoalMl)} ml.',
          '• Steps: ${_n(d.steps)} of ${_n(d.stepGoal)} (${d.stepSource}).',
          '• Burned about ${_n(d.burnedKcal)} kcal from activity.',
          if (d.latestHeartRate != null)
            '• Heart rate: ${d.latestHeartRate} bpm'
                '${d.maxHeartRate != null ? ', highest ${d.maxHeartRate}' : ''}.',
          if (d.sleepMinutes != null)
            '• Sleep last night: ${d.sleepMinutes! ~/ 60} h ${d.sleepMinutes! % 60} min.',
          '• Workouts: ${d.workoutsToday} today, ${d.workoutsThisWeek} this week.',
        ];
        final lack = _lacking(d);
        if (lack.isNotEmpty) {
          lines.add('Biggest gap: ${_gapText(lack.first)}.');
        }
        return CoachReply(
          lines.join('\n'),
          followUps: const ['What am I short on?', 'What should I eat?'],
        );

      case CoachTopic.calories:
        if (d.kcalEaten == 0) {
          return CoachReply(
            'Nothing logged yet today. Your target is ${_n(d.kcalTarget)} kcal.',
            followUps: const ['What should I eat?'],
          );
        }
        return CoachReply(
          kcalLeft >= 0
              ? 'You have eaten ${_n(d.kcalEaten)} kcal: ${_n(kcalLeft)} kcal left of ${_n(d.kcalTarget)}.'
              : 'You are ${_n(-kcalLeft)} kcal over today\'s ${_n(d.kcalTarget)} kcal. '
                    'A walk helps: about ${_n(-kcalLeft / 0.04)} steps burns that.',
          followUps: const ['Biggest meal', 'What should I eat?'],
        );

      case CoachTopic.protein:
        final left = d.proteinTarget - d.proteinEaten;
        return CoachReply(
          left > 0
              ? '${_n(d.proteinEaten)} g protein so far, ${_n(left)} g to go '
                    '(target ${_n(d.proteinTarget)} g).'
                    '${d.suggestions.isEmpty ? '' : ' Easy wins: ${d.suggestions.take(3).map((f) => f.name.split(',').first).join(', ')}.'}'
              : 'Protein done: ${_n(d.proteinEaten)} g of ${_n(d.proteinTarget)} g. Nice.',
          followUps: const ['What should I eat?', 'Today\'s summary'],
        );

      case CoachTopic.carbs:
        return CoachReply(
          'Carbs: ${_n(d.carbsEaten)} of ${_n(d.carbsTarget)} g today.',
          followUps: const ['Fattiest meal'],
        );

      case CoachTopic.fat:
        return CoachReply(
          'Fat: ${_n(d.fatEaten)} of ${_n(d.fatTarget)} g today.',
          followUps: const ['Fattiest meal'],
        );

      case CoachTopic.fattiest:
        if (d.foodLogs.isEmpty) {
          return const CoachReply('No food logged today yet.');
        }
        final topFood = d.foodLogs.reduce((a, b) => a.fatG >= b.fatG ? a : b);
        final meals = _byMeal(d).entries.toList()
          ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
        final m = meals.first;
        return CoachReply(
          'Fattiest meal: ${m.key.label} with ${_n(m.value.$2)} g fat. '
          'Single fattiest food: ${topFood.foodName} (${_n(topFood.fatG)} g).'
          '${topFood.oilLevel != null ? ' Choosing light oil saves about 4.5 g fat per teaspoon.' : ''}',
          followUps: const ['What did I overdo?', 'Biggest meal'],
        );

      case CoachTopic.biggestMeal:
        if (d.foodLogs.isEmpty) {
          return const CoachReply('No food logged today yet.');
        }
        final meals = _byMeal(d).entries.toList()
          ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
        return CoachReply(
          'Biggest meal: ${meals.first.key.label}, ${_n(meals.first.value.$1)} kcal'
          '${d.kcalEaten > 0 ? ' (${(meals.first.value.$1 / d.kcalEaten * 100).round()}% of today)' : ''}.',
          followUps: const ['Fattiest meal'],
        );

      case CoachTopic.lacking:
        final lack = _lacking(d);
        if (lack.isEmpty) {
          return const CoachReply(
            'Nothing is short right now: protein, water and steps are all close to target.',
          );
        }
        return CoachReply(
          'You are short on:\n${lack.map((g) => '• ${_gapText(g)}').join('\n')}',
          followUps: const ['What should I eat?', 'Steps to go'],
        );

      case CoachTopic.over:
        final over = _over(d);
        if (over.isEmpty) {
          return const CoachReply(
            'Nothing is over target today. Good balance.',
          );
        }
        return CoachReply(
          'Over target today:\n${over.map((o) => '• ${o.$1}: ${_n(o.$2)} ${o.$3} over').join('\n')}',
          followUps: const ['Fattiest meal', 'Biggest meal'],
        );

      case CoachTopic.steps:
        final left = math.max(0, d.stepGoal - d.steps);
        return CoachReply(
          left == 0
              ? 'Step goal done: ${_n(d.steps)} steps (${d.stepSource}).'
              : '${_n(d.steps)} steps so far (${d.stepSource}), ${_n(left)} to go. '
                    'That is about ${(left / 110).round()} minutes of brisk walking.',
          followUps: const ['How much water?', 'Today\'s summary'],
        );

      case CoachTopic.water:
        final left = math.max(0, d.waterGoalMl - d.waterMl);
        return CoachReply(
          left == 0
              ? 'Water goal done: ${_n(d.waterMl)} ml.'
              : '${_n(d.waterMl)} of ${_n(d.waterGoalMl)} ml. Drink ${_n(left)} ml more, '
                    'about ${(left / 250).ceil()} glasses.',
          followUps: const ['Steps to go'],
        );

      case CoachTopic.heart:
        if (d.latestHeartRate == null && d.restingHeartRate == null) {
          return const CoachReply(
            'No heart rate today. Turn on Health Connect in Settings and let your watch app share heart rate.',
          );
        }
        return CoachReply(
          [
            if (d.latestHeartRate != null)
              'Latest: ${d.latestHeartRate} bpm'
                  '${d.latestHeartRateAt != null ? ' at ${_time(d.latestHeartRateAt!)}' : ''}.',
            if (d.maxHeartRate != null) 'Highest today: ${d.maxHeartRate} bpm.',
            if (d.minHeartRate != null) 'Lowest today: ${d.minHeartRate} bpm.',
            if (d.restingHeartRate != null)
              'Resting: ${d.restingHeartRate} bpm.',
          ].join(' '),
          followUps: const ['How did I sleep?'],
        );

      case CoachTopic.sleep:
        final s = d.sleepMinutes;
        if (s == null) {
          return const CoachReply(
            'No sleep data for last night. If your watch tracks sleep, allow it in Health Connect.',
          );
        }
        return CoachReply(
          'You slept ${s ~/ 60} h ${s % 60} min last night.'
          '${s < 7 * 60 ? ' Aim for 7 to 9 hours for recovery.' : ' That is a good amount.'}',
        );

      case CoachTopic.workout:
        return CoachReply(
          d.workoutsToday > 0
              ? 'Done ${d.workoutsToday} workout${d.workoutsToday == 1 ? '' : 's'} today'
                    '${d.lastWorkoutName != null ? ' (${d.lastWorkoutName})' : ''}, '
                    '${d.workoutsThisWeek} this week. Great work.'
              : 'No workout yet today; ${d.workoutsThisWeek} this week. '
                    'Tap Start on the Workouts tab when you are ready.',
          followUps: const ['Today\'s summary'],
        );

      case CoachTopic.weight:
        if (d.weightKg == null) {
          return const CoachReply(
            'No weigh-in yet. Log one with the + button.',
          );
        }
        final g = d.goalWeightKg;
        return CoachReply(
          g == null
              ? 'Latest weight: ${d.weightKg!.toStringAsFixed(1)} kg.'
              : 'Latest weight: ${d.weightKg!.toStringAsFixed(1)} kg, goal ${g.toStringAsFixed(1)} kg '
                    '(${(d.weightKg! - g).abs().toStringAsFixed(1)} kg to go).',
        );

      case CoachTopic.suggest:
        if (kcalLeft <= 50) {
          return const CoachReply(
            'You have reached today\'s calories. If hungry, pick something light: cucumber, buttermilk (moru) or a cup of tea without sugar.',
          );
        }
        final proteinLeft = d.proteinTarget - d.proteinEaten;
        // Non-veg and egg eaters get two short lists (non-veg, then veg);
        // vegetarians and vegans one list of what they eat.
        bool meaty(FoodItem f) =>
            DietCompatibility.inferPattern(f).index > DietPattern.veg.index;
        final split = d.foodPattern.index > DietPattern.veg.index;
        final firstPicks = split
            ? d.suggestions.where(meaty).take(3).toList()
            : d.suggestions.take(4).toList();
        final vegPicks = split
            ? d.suggestions.where((f) => !meaty(f)).take(3).toList()
            : const <FoodItem>[];
        final picks = [...firstPicks, ...vegPicks];
        String line(FoodItem f) =>
            '• ${EverydayProteins.labelFor(f.id) ?? f.name.split(',').first}, '
            '${f.servingLabel}: ${_n(f.calories)} kcal, ${_n(f.proteinG)} g protein';
        final why = switch (d.goal) {
          GoalType.lose ||
          GoalType.fatLoss => 'lean picks, most protein for the calories',
          GoalType.weightGain => 'filling picks with more calories',
          GoalType.gain => 'protein-rich picks to build muscle',
          GoalType.maintain => 'easy protein picks',
        };
        return CoachReply(
          [
            'You have ${_n(kcalLeft)} kcal'
                '${proteinLeft > 0 ? ' and ${_n(proteinLeft)} g protein' : ''} left.',
            if (picks.isNotEmpty && !split) ...[
              '${d.foodPattern.label} foods that fit ($why):',
              for (final f in firstPicks) line(f),
            ],
            if (split && firstPicks.isNotEmpty) ...[
              '${d.foodPattern == DietPattern.egg ? 'Eggs' : 'Non-veg'} ($why):',
              for (final f in firstPicks) line(f),
            ],
            if (vegPicks.isNotEmpty) ...[
              'Veg:',
              for (final f in vegPicks) line(f),
            ],
          ].join('\n'),
          followUps: const ['What am I short on?', 'High protein foods'],
        );

      case CoachTopic.week:
        final w = d.week;
        if (w == null) {
          return const CoachReply(
            'Not enough days logged yet for a weekly view.',
          );
        }
        return CoachReply(
          [
            'Last 7 days (food averages use the ${w.daysWithFood} '
                '${w.daysWithFood == 1 ? 'day' : 'days'} with food logged):',
            for (final a in d.weekAdvice.take(4)) '• ${a.title}: ${a.detail}',
          ].join('\n'),
          title: 'This week',
          stats: [
            CoachStat('Avg kcal', _n(w.avgCalories)),
            CoachStat('Avg protein', '${_n(w.avgProteinG)} g'),
            CoachStat('Avg steps', _n(w.avgSteps)),
            CoachStat('Workouts', '${w.workouts}'),
          ],
          actions: const [
            CoachAction(CoachActionKind.openProgress, 'Open progress'),
          ],
          followUps: const [
            'What should I improve?',
            'What should I train today?',
          ],
        );

      case CoachTopic.yesterday:
        if (d.yesterdayKcal == null) {
          return const CoachReply('Nothing saved for yesterday.');
        }
        final diff = d.kcalEaten - d.yesterdayKcal!;
        return CoachReply(
          'Yesterday you ate ${_n(d.yesterdayKcal!)} kcal with '
          '${_n(d.yesterdayProtein ?? 0)} g protein, walked '
          '${_n(d.yesterdaySteps ?? 0)} steps and drank '
          '${_n(d.yesterdayWaterMl ?? 0)} ml water. Today so far: '
          '${_n(d.kcalEaten)} kcal (${diff >= 0 ? '${_n(diff)} more' : '${_n(-diff)} less'}).',
          title: 'Yesterday',
          stats: [
            CoachStat('kcal', _n(d.yesterdayKcal!)),
            CoachStat('Protein', '${_n(d.yesterdayProtein ?? 0)} g'),
            CoachStat('Steps', _n(d.yesterdaySteps ?? 0)),
          ],
          followUps: const ['Today\'s summary', 'This week'],
        );

      case CoachTopic.improve:
        final list = d.todayAdvice;
        if (list.isEmpty) {
          return reply(CoachTopic.lacking, d);
        }
        return CoachReply(
          list.map((a) => '• ${a.title}. ${a.detail}').join('\n'),
          title: list.first.isGood ? 'On track' : 'What to improve today',
          actions: [
            if (list.any((a) => a.topic == AdviceTopic.water))
              const CoachAction(
                CoachActionKind.logWater,
                'Log 250 ml water',
                amountMl: 250,
              ),
            if (list.any((a) => a.topic == AdviceTopic.protein))
              const CoachAction(CoachActionKind.openFood, 'Find food'),
          ],
          followUps: const ['What should I eat?', 'This week'],
        );

      case CoachTopic.trainToday:
        return _trainToday(d);

      case CoachTopic.lastWorkout:
        if (d.sessions.isEmpty) {
          return const CoachReply(
            'No finished workouts yet. Start one from the Workouts tab.',
            actions: [
              CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
            ],
          );
        }
        final s = d.sessions.last;
        final byId = {for (final e in d.exercises) e.id: e.name};
        final names = s.setLogs
            .where((l) => l.completed)
            .map((l) => byId[l.exerciseId] ?? l.exerciseId)
            .toSet()
            .take(5)
            .toList();
        final days = DateTime(d.now.year, d.now.month, d.now.day)
            .difference(
              DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day),
            )
            .inDays;
        return CoachReply(
          '${s.dayLabel ?? s.routineName}, '
          '${days == 0
              ? 'today'
              : days == 1
              ? 'yesterday'
              : '$days days ago'}: '
          '${names.join(', ')}.',
          title: 'Last workout',
          stats: [
            CoachStat('Time', '${(s.elapsedSeconds / 60).round()} min'),
            CoachStat('Sets', '${s.completedSets}'),
            CoachStat('Volume', '${_n(s.totalVolumeKg)} kg'),
            if (s.estimatedCalories > 0)
              CoachStat('kcal', _n(s.estimatedCalories)),
          ],
          followUps: const [
            'My personal records',
            'What should I train today?',
          ],
        );

      case CoachTopic.records:
        final best = <String, (double, int)>{};
        for (final s in d.sessions) {
          for (final l in s.setLogs) {
            if (!l.completed || l.weightKg == null || l.weightKg! <= 0) {
              continue;
            }
            final cur = best[l.exerciseId];
            if (cur == null || l.weightKg! > cur.$1) {
              best[l.exerciseId] = (l.weightKg!, l.reps);
            }
          }
        }
        if (best.isEmpty) {
          return const CoachReply(
            'No weighted sets logged yet. Log kg in your sets and I will track your best lifts.',
          );
        }
        final byId = {for (final e in d.exercises) e.id: e.name};
        final top = best.entries.toList()
          ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
        return CoachReply(
          top
              .take(6)
              .map(
                (e) =>
                    '• ${byId[e.key] ?? e.key}: ${e.value.$1.toStringAsFixed(e.value.$1 % 1 == 0 ? 0 : 1)} kg × ${e.value.$2}',
              )
              .join('\n'),
          title: 'Your best lifts',
          followUps: const ['Last workout'],
        );

      case CoachTopic.body:
        final h = d.heightCm;
        final w = d.weightKg;
        if (h == null || w == null || h <= 0) {
          return const CoachReply(
            'Add your height and weight in Edit profile first.',
          );
        }
        final bmi = w / math.pow(h / 100, 2);
        // WHO Asian cut-offs are lower than the general ones.
        final band = bmi < 18.5
            ? 'underweight'
            : bmi < 23
            ? 'healthy'
            : bmi < 27.5
            ? 'above the healthy range for South Asians'
            : 'in the obese range for South Asians';
        return CoachReply(
          'BMI ${bmi.toStringAsFixed(1)}: $band (Asian cut-offs: 18.5 to 23 is '
          'healthy). BMI does not see muscle, so a waist under half your height '
          'is a better check.\n'
          '${d.bmr != null ? 'Your body burns about ${_n(d.bmr!)} kcal a day at rest (BMR)' : ''}'
          '${d.tdee != null ? ' and about ${_n(d.tdee!)} kcal with your activity (maintenance).' : '.'} '
          'Your target is ${_n(d.kcalTarget)} kcal for your goal (${d.goal.label.toLowerCase()}).',
          title: 'Your body numbers',
          stats: [
            CoachStat('BMI', bmi.toStringAsFixed(1)),
            if (d.bmr != null) CoachStat('BMR', _n(d.bmr!)),
            if (d.tdee != null) CoachStat('Maintenance', _n(d.tdee!)),
            CoachStat('Target', _n(d.kcalTarget)),
          ],
          followUps: const [
            'How long to my goal?',
            'How much protein should I eat?',
          ],
        );

      case CoachTopic.goal:
        final w = d.weightKg;
        final g = d.goalWeightKg;
        if (w == null || g == null) {
          return const CoachReply(
            'Set a goal weight in Profile > Progress (Goal weight > Change) and I can estimate the time.',
            actions: [
              CoachAction(CoachActionKind.openProgress, 'Open progress'),
            ],
          );
        }
        final diff = g - w;
        final pace = d.paceKgPerWeek;
        if (diff.abs() < 0.3) {
          return CoachReply(
            'You are at your goal (${w.toStringAsFixed(1)} kg). Switch to maintain to keep it.',
            title: 'Goal reached',
          );
        }
        final sameDirection =
            pace != null && pace != 0 && pace.sign == diff.sign;
        final weeks = sameDirection ? (diff / pace).abs().ceil() : null;
        return CoachReply(
          '${diff.abs().toStringAsFixed(1)} kg to ${diff < 0 ? 'lose' : 'gain'} '
          '(${w.toStringAsFixed(1)} now, goal ${g.toStringAsFixed(1)} kg).'
          '${weeks != null ? ' At ${pace!.abs().toStringAsFixed(2)} kg a week that is about $weeks weeks.' : ' Your current goal does not move you that way; change it in Edit profile.'}',
          title: 'Goal progress',
          stats: [
            CoachStat('Now', '${w.toStringAsFixed(1)} kg'),
            CoachStat('Goal', '${g.toStringAsFixed(1)} kg'),
            if (weeks != null) CoachStat('Weeks', '$weeks'),
          ],
          followUps: const ['Losing fat', 'My BMI and calories'],
        );

      case CoachTopic.thanks:
        return CoachReply(
          'Any time, ${d.name}. Keep going!',
          followUps: const ['What should I improve?'],
        );

      case CoachTopic.motivate:
        final win = d.steps >= d.stepGoal
            ? 'you already hit your step goal'
            : d.workoutsThisWeek > 0
            ? 'you have ${d.workoutsThisWeek} workout${d.workoutsThisWeek == 1 ? '' : 's'} this week'
            : 'every day you log is a step forward';
        return CoachReply(
          'Tired days happen. Remember $win. Do the smallest thing now: a '
          '10 minute walk, one glass of water, or just your first warm-up set. '
          'Starting is the hard part.',
          title: 'You have got this',
          actions: const [
            CoachAction(
              CoachActionKind.logWater,
              'Log 250 ml water',
              amountMl: 250,
            ),
            CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
          ],
        );

      case CoachTopic.greeting:
      case CoachTopic.smallTalk:
      case CoachTopic.food:
      case CoachTopic.exercise:
      case CoachTopic.fact:
      case CoachTopic.help:
        return const CoachReply(
          'Ask me in English or Manglish:\n'
          '• Your day, yesterday or week: calories, protein, water, steps, sleep, heart rate, what to improve.\n'
          '• Food: "calories in 2 chapati", "150 g chicken protein", "puttu vs appam", '
          '"high protein veg foods", "snacks under 200 kcal", "plan my dinner".\n'
          '• Logging: "log 2 eggs for breakfast", "add 500 ml water", "my weight is 74.5".\n'
          '• History: "what did I eat yesterday", "how many eggs did I eat this week", '
          '"last time I did bench press", "my weight trend".\n'
          '• Workouts: what to train today, "biceps exercises with dumbbells", '
          '"home leg workout", "alternative to squats", "how to do a lat pulldown", best lifts.\n'
          '• Numbers: "1RM 80 kg x 5", "calories burned in 30 min running", '
          '"burn off a porotta", "steps to burn 300 kcal", "75 kg in lbs", BMI, how long to your goal.\n'
          '• Periods: next period, late or not, cycle phase, cramps relief, food and exercise on your period, reminders.\n'
          '• Calorie balance: "am I in a deficit?", "my surplus this month".\n'
          '• Find any page: "where is the calculator", "open settings", "show the guide".\n'
          '• Tips: protein, creatine, fat loss, muscle, soreness, sleep, Kerala food and more.',
          title: 'What I can do',
          followUps: starterQuestions,
        );
    }
  }

  static const _mainMuscles = [
    MuscleGroup.chest,
    MuscleGroup.back,
    MuscleGroup.legs,
    MuscleGroup.shoulders,
    MuscleGroup.arms,
    MuscleGroup.core,
  ];

  /// Today's plan, or the muscle trained least in the last 7 days with
  /// three exercises for it.
  static CoachReply _trainToday(CoachData d) {
    if (d.todayPlanName != null && d.todayPlanCount > 0) {
      return CoachReply(
        'Your plan for today is ${d.todayPlanName} '
        '(${d.todayPlanCount} exercises). Open Workouts and tap Start.',
        title: 'Today\'s workout',
        actions: const [
          CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
        ],
        followUps: const ['Last workout'],
      );
    }
    final byId = {for (final e in d.exercises) e.id: e};
    final since = d.now.subtract(const Duration(days: 7));
    final sets = {for (final m in _mainMuscles) m: 0};
    for (final s in d.sessions.where((s) => s.startedAt.isAfter(since))) {
      for (final l in s.setLogs.where((l) => l.completed)) {
        final m = byId[l.exerciseId]?.muscleGroup;
        if (m != null && sets.containsKey(m)) sets[m] = sets[m]! + 1;
      }
    }
    final order = _mainMuscles.toList()
      ..sort((a, b) => sets[a]!.compareTo(sets[b]!));
    final target = order.first;
    final picks = d.exercises
        .where(
          (e) =>
              e.muscleGroup == target &&
              e.category == WorkoutCategory.gym &&
              e.difficulty != DifficultyLevel.advanced,
        )
        .take(3)
        .map((e) => e.name)
        .toList();
    return CoachReply(
      'In the last 7 days ${target.label.toLowerCase()} had the fewest sets '
      '(${sets[target]}). Try: ${picks.isEmpty ? 'any ${target.label.toLowerCase()} exercise' : picks.join(', ')}. '
      '3 sets of 8 to 12 reps each.',
      title: 'Train ${target.label.toLowerCase()} today',
      stats: [
        for (final m in _mainMuscles.take(4))
          CoachStat(m.label, '${sets[m]} sets'),
      ],
      actions: const [
        CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
      ],
      followUps: [
        if (picks.isNotEmpty) 'How to do ${picks.first}',
        'Last workout',
      ],
    );
  }

  static String _gapText((String, double, String) g) => switch (g.$1) {
    'steps' => '${_n(g.$2)} steps to go',
    'water' => '${_n(g.$2)} ml water',
    _ => '${_n(g.$2)} ${g.$3} ${g.$1}',
  };
}
