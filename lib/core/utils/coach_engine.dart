import 'dart:math' as math;

import '../models/fitness_models.dart';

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
}

class CoachReply {
  const CoachReply(this.text, {this.followUps = const []});

  final String text;

  /// Questions offered as chips under the answer.
  final List<String> followUps;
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
}

/// A small on-device assistant: understands everyday questions (English and
/// a little Manglish) about today's data and answers from it. No internet,
/// nothing leaves the phone, no invented numbers.
abstract final class CoachEngine {
  static const starterQuestions = [
    'Today\'s summary',
    'What am I short on?',
    'What did I overdo?',
    'Steps to go',
    'How much water?',
    'Heart rate today',
    'Fattiest meal',
    'What should I eat?',
  ];

  static const List<(CoachTopic, List<String>)> _keywords = [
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
    (CoachTopic.help, ['help', 'what can you', 'hi', 'hello', 'hey']),
  ];

  /// Which topic a free-text question is about.
  static CoachTopic topicOf(String question) {
    final q = ' ${question.toLowerCase().trim()} ';
    for (final (topic, words) in _keywords) {
      if (words.any(q.contains)) return topic;
    }
    return CoachTopic.help;
  }

  static CoachReply answer(String question, CoachData d) =>
      reply(topicOf(question), d);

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

  static CoachReply reply(CoachTopic topic, CoachData d) {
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
        final picks = d.suggestions.take(3).toList();
        final proteinLeft = d.proteinTarget - d.proteinEaten;
        return CoachReply(
          [
            'You have ${_n(kcalLeft)} kcal'
                '${proteinLeft > 0 ? ' and ${_n(proteinLeft)} g protein' : ''} left.',
            if (picks.isNotEmpty)
              'Good fits: ${picks.map((f) => '${f.name} (${_n(f.calories)} kcal, ${_n(f.proteinG)} g protein)').join('; ')}.',
          ].join(' '),
          followUps: const ['What am I short on?'],
        );

      case CoachTopic.help:
        return const CoachReply(
          'I can tell you about today from your data: summary, calories, protein, '
          'what you are short on or over, steps, water, heart rate, sleep, workouts, '
          'weight, your fattiest or biggest meal, and what to eat next.',
          followUps: starterQuestions,
        );
    }
  }

  static String _gapText((String, double, String) g) => switch (g.$1) {
    'steps' => '${_n(g.$2)} steps to go',
    'water' => '${_n(g.$2)} ml water',
    _ => '${_n(g.$2)} ${g.$3} ${g.$1}',
  };
}
