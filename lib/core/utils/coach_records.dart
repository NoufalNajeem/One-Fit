import 'dart:math' as math;

import '../models/fitness_models.dart';
import 'coach_engine.dart';
import 'coach_skills.dart';

/// Kai's look-ups in your own records: workouts by day, heart rate with
/// times, calories burned, last meal, fibre, distance, macros, muscles
/// trained and ideal weight. Pure; each returns null when the question is
/// not for it.
abstract final class CoachRecords {
  static String n(num v) => CoachFormat.n(v);

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  static String date(DateTime t) =>
      '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';

  static String duration(int seconds) {
    final m = (seconds / 60).round();
    if (m < 60) return '$m min';
    return '${m ~/ 60} h ${m % 60} min';
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  // --------------------------------------------------------------- workouts

  static final _workoutAsk = RegExp(
    r'(last|past|previous) (week|7 days)\S* workouts?|workouts? (this|last|past) week|'
    r'\bmy workouts\b|workout (history|log|diary|list)|(show|list)( me)?( my)? (workouts|training|sessions)|'
    r'what (did|have) i (train|trained|lift|lifted|do in the gym|do at the gym)|'
    r'workouts? (yesterday|today|on (monday|tuesday|wednesday|thursday|friday|saturday|sunday))|'
    r'how (many|much) (sets|volume|time) .*(week|today)|how long (did|have) i (trained|train|work(ed)? ?out)|'
    r'total (volume|sets|training time)|workouts? did i do|gym this week',
  );

  /// "last week's workouts", "workouts this week", "what did I train
  /// yesterday": each session by day with name, time, sets, kg lifted and
  /// the exercises with sets, reps and top weight.
  static CoachReply? workoutLog(String q, CoachData d) {
    if (!_workoutAsk.hasMatch(q)) return null;
    final today = _day(d.now);
    DateTime from;
    DateTime to = today.add(const Duration(days: 1));
    String period;
    if (q.contains('yesterday')) {
      from = today.subtract(const Duration(days: 1));
      to = today;
      period = 'yesterday';
    } else if (RegExp(r'\btoday\b').hasMatch(q)) {
      from = today;
      period = 'today';
    } else if (q.contains('this week')) {
      from = today.subtract(Duration(days: today.weekday - 1));
      period = 'this week';
    } else {
      final dayMatch = RegExp(
        r'(monday|tuesday|wednesday|thursday|friday|saturday|sunday)',
      ).firstMatch(q);
      if (dayMatch != null) {
        const names = [
          'monday',
          'tuesday',
          'wednesday',
          'thursday',
          'friday',
          'saturday',
          'sunday',
        ];
        var back =
            (today.weekday - (names.indexOf(dayMatch.group(1)!) + 1)) % 7;
        if (back == 0) back = 7;
        from = today.subtract(Duration(days: back));
        to = from.add(const Duration(days: 1));
        period =
            'on ${dayMatch.group(1)![0].toUpperCase()}${dayMatch.group(1)!.substring(1)}';
      } else {
        from = today.subtract(const Duration(days: 6));
        period = 'in the last 7 days';
      }
    }
    final list =
        d.sessions
            .where(
              (s) => !s.startedAt.isBefore(from) && s.startedAt.isBefore(to),
            )
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    if (list.isEmpty) {
      return CoachReply(
        'No workouts logged $period. Open Workouts and tap Start; every set you tick is saved here.',
        title: 'Workouts $period',
        topic: CoachTopic.workout,
        actions: const [
          CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
        ],
        followUps: const ['What should I train today?'],
      );
    }
    final names = {for (final e in d.exercises) e.id: e.name};
    final lines = <String>[];
    var totalSets = 0;
    var totalSeconds = 0;
    var totalKg = 0.0;
    for (final s in list) {
      final done = s.setLogs.where((l) => l.completed).toList();
      final secs = s.elapsedSeconds > 0
          ? s.elapsedSeconds
          : (s.finishedAt?.difference(s.startedAt).inSeconds ?? 0);
      final kg = done.fold<double>(0, (a, l) => a + (l.weightKg ?? 0) * l.reps);
      totalSets += done.length;
      totalSeconds += secs;
      totalKg += kg;
      lines.add(
        '• ${date(s.startedAt)}, ${time(s.startedAt)}: ${s.dayLabel ?? s.routineName} '
        '(${duration(secs)}, ${done.length} sets${kg > 0 ? ', ${n(kg)} kg lifted' : ''})',
      );
      // Exercises in the order done.
      final order = <String>[];
      for (final l in done) {
        if (!order.contains(l.exerciseId)) order.add(l.exerciseId);
      }
      for (final id in order) {
        final sets = done.where((l) => l.exerciseId == id).toList();
        final reps = sets.map((l) => l.reps).toList();
        final lo = reps.reduce(math.min);
        final hi = reps.reduce(math.max);
        final top = sets.map((l) => l.weightKg ?? 0).fold<double>(0, math.max);
        lines.add(
          '    ${names[id] ?? id}: ${sets.length} × ${lo == hi ? '$lo' : '$lo–$hi'}'
          '${top > 0 ? ' @ ${CoachFormat.d1(top)} kg' : ''}',
        );
      }
    }
    if (RegExp(r'how (long|many|much)|total').hasMatch(q)) {
      lines.insert(
        0,
        '${list.length} workout${list.length == 1 ? '' : 's'} $period: ${duration(totalSeconds)}, '
        '$totalSets sets${totalKg > 0 ? ', ${n(totalKg)} kg lifted' : ''}.',
      );
    }
    return CoachReply(
      lines.join('\n'),
      title: 'Workouts $period',
      topic: CoachTopic.workout,
      stats: [
        CoachStat('Workouts', '${list.length}'),
        CoachStat('Time', duration(totalSeconds)),
        CoachStat('Sets', '$totalSets'),
        if (totalKg > 0) CoachStat('Lifted', '${n(totalKg)} kg'),
      ],
      actions: const [
        CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
      ],
      followUps: const [
        'Which muscles did I train this week?',
        'My best lifts',
      ],
    );
  }

  static const _groupWords = <String, MuscleGroup>{
    'chest': MuscleGroup.chest,
    'back': MuscleGroup.back,
    'leg': MuscleGroup.legs,
    'shoulder': MuscleGroup.shoulders,
    'arm': MuscleGroup.arms,
    'bicep': MuscleGroup.arms,
    'tricep': MuscleGroup.arms,
    'core': MuscleGroup.core,
    'abs': MuscleGroup.core,
  };

  /// "which muscles did I train this week", "when did I last train legs",
  /// "days since my last workout".
  static CoachReply? muscles(String q, CoachData d) {
    final which = RegExp(
      r'(which|what) (muscles?|body ?parts?) (did|have) i (train|trained|work|worked|hit)|muscles? (trained|worked) this week|muscle balance',
    ).hasMatch(q);
    final lastGroup = RegExp(
      r'when (did|was) i (last )?(train|trained|work|worked|do|did|hit) (my )?(\w+)',
    ).firstMatch(q);
    final since = RegExp(
      r'(how long|how many days) since (my )?(last )?(workout|gym|i trained|training)|days since (my )?(last )?workout|when (was|did) (my )?last workout',
    ).hasMatch(q);
    if (!which && lastGroup == null && !since) return null;
    final byId = {for (final e in d.exercises) e.id: e};
    final today = _day(d.now);
    if (since ||
        (lastGroup != null &&
            RegExp(r'^(workout|gym|out|training)$')
                .hasMatch(lastGroup.group(5)!))) {
      if (d.sessions.isEmpty) {
        return const CoachReply(
          'No workouts logged yet. Your first one starts the streak!',
          title: 'Last workout',
        );
      }
      final last = d.sessions.last;
      final days = today.difference(_day(last.startedAt)).inDays;
      final when = days == 0
          ? 'today'
          : days == 1
          ? 'yesterday'
          : '$days days ago';
      return CoachReply(
        'Your last workout was ${last.dayLabel ?? last.routineName} $when (${date(last.startedAt)}).'
        '${days >= 3 ? ' Time to get back in: even 20 minutes counts.' : ''}',
        title: 'Last workout',
        topic: CoachTopic.lastWorkout,
        followUps: const ['What should I train today?', 'Last week workouts'],
      );
    }
    if (lastGroup != null) {
      final word = lastGroup.group(5)!;
      MuscleGroup? group;
      for (final e in _groupWords.entries) {
        if (word.startsWith(e.key)) group = e.value;
      }
      if (group == null) return null;
      for (final s in d.sessions.reversed) {
        final hit = s.setLogs.any(
          (l) => l.completed && byId[l.exerciseId]?.muscleGroup == group,
        );
        if (!hit) continue;
        final days = today.difference(_day(s.startedAt)).inDays;
        final when = days == 0
            ? 'today'
            : days == 1
            ? 'yesterday'
            : '$days days ago';
        return CoachReply(
          'You last trained ${group.label.toLowerCase()} $when, in ${s.dayLabel ?? s.routineName} (${date(s.startedAt)}).'
          '${days >= 7 ? ' Over a week ago: give it a session soon.' : ''}',
          title: '${group.label}: last trained',
          topic: CoachTopic.workout,
          followUps: ['${group.label} exercises', 'Last week workouts'],
        );
      }
      return CoachReply(
        'No ${group.label.toLowerCase()} sets logged yet.',
        title: '${group.label}: last trained',
        followUps: ['${group.label} exercises'],
      );
    }
    final from = today.subtract(const Duration(days: 6));
    final count = <MuscleGroup, int>{};
    for (final s in d.sessions.where((s) => !s.startedAt.isBefore(from))) {
      for (final l in s.setLogs.where((l) => l.completed)) {
        final g = byId[l.exerciseId]?.muscleGroup;
        if (g != null) count[g] = (count[g] ?? 0) + 1;
      }
    }
    if (count.isEmpty) {
      return const CoachReply(
        'No sets logged in the last 7 days.',
        title: 'Muscles this week',
        followUps: ['What should I train today?'],
      );
    }
    final missed = [
      for (final g in const [
        MuscleGroup.chest,
        MuscleGroup.back,
        MuscleGroup.legs,
        MuscleGroup.shoulders,
        MuscleGroup.arms,
        MuscleGroup.core,
      ])
        if (!count.containsKey(g)) g.label.toLowerCase(),
    ];
    final sorted = count.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return CoachReply(
      [
        for (final e in sorted) '• ${e.key.label}: ${e.value} sets',
        if (missed.isNotEmpty) 'Not trained yet: ${missed.join(', ')}.',
        'About 10 to 20 hard sets per muscle a week builds muscle.',
      ].join('\n'),
      title: 'Muscles in the last 7 days',
      topic: CoachTopic.workout,
      followUps: [
        if (missed.isNotEmpty)
          '${missed.first[0].toUpperCase()}${missed.first.substring(1)} exercises',
        'Last week workouts',
      ],
    );
  }

  // ------------------------------------------------------------ heart rate

  /// "heart rate", "lowest heart rate today", "max bpm", "heart rate during
  /// workout": now, lowest and highest with their times, average, resting.
  static CoachReply? heart(String q, CoachData d) {
    if (!RegExp(r'heart|\bbpm\b|pulse|\bhr\b').hasMatch(q)) return null;
    final series = [...d.heartRateSeries]..sort((a, b) => a.$1.compareTo(b.$1));
    if (series.isEmpty) return null;
    final workout = RegExp(r'workout|exercise|gym|training').hasMatch(q);
    var points = series;
    var scope = 'today';
    if (workout) {
      final today = _day(d.now);
      final windows = [
        for (final s in d.sessions.where((s) => _day(s.startedAt) == today))
          (
            s.startedAt,
            s.finishedAt ??
                s.startedAt.add(Duration(seconds: s.elapsedSeconds)),
          ),
      ];
      final inside = series
          .where(
            (p) =>
                windows.any((w) => !p.$1.isBefore(w.$1) && !p.$1.isAfter(w.$2)),
          )
          .toList();
      if (inside.isEmpty) {
        return const CoachReply(
          'No heart-rate readings during a workout today. Wear the watch while you train.',
          title: 'Heart rate in workouts',
        );
      }
      points = inside;
      scope = 'during today\'s workout';
    }
    final low = points.reduce((a, b) => b.$2 < a.$2 ? b : a);
    final high = points.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final latest = points.last;
    final avg = points.fold<int>(0, (a, p) => a + p.$2) / points.length;
    final rest = d.restingHeartRate;
    final ago = d.now.difference(latest.$1).inMinutes;
    final note = high.$2 > 100 && !workout
        ? 'The high was ${high.$2} bpm at ${time(high.$1)}: normal if you were moving then.'
        : low.$2 < 50
        ? 'A low under 50 is common when fit or asleep; see a doctor if you feel dizzy.'
        : 'All in a usual range.';
    final lead = RegExp(r'low|lowest|min').hasMatch(q)
        ? 'Lowest ${low.$2} bpm at ${time(low.$1)}.'
        : RegExp(r'high|highest|max|peak').hasMatch(q)
        ? 'Highest ${high.$2} bpm at ${time(high.$1)}.'
        : q.contains('resting') && rest != null
        ? 'Resting $rest bpm. A lower resting rate usually means better fitness.'
        : null;
    return CoachReply(
      [
        ?lead,
        'Latest ${latest.$2} bpm at ${time(latest.$1)}${ago > 90 ? ' (${ago ~/ 60} h ago; sync the watch for newer)' : ''}.',
        '• Lowest: ${low.$2} bpm at ${time(low.$1)}',
        '• Highest: ${high.$2} bpm at ${time(high.$1)}',
        '• Average: ${avg.round()} bpm from ${points.length} readings',
        if (rest != null) '• Resting: $rest bpm',
        note,
      ].join('\n'),
      title: 'Heart rate $scope',
      topic: CoachTopic.heart,
      stats: [
        CoachStat('Now', '${latest.$2}'),
        CoachStat('Low', '${low.$2}'),
        CoachStat('High', '${high.$2}'),
        if (rest != null)
          CoachStat('Resting', '$rest')
        else
          CoachStat('Average', '${avg.round()}'),
      ],
      followUps: [
        if (!workout) 'Heart rate during workout',
        'Sleep last night',
      ],
    );
  }

  // -------------------------------------------------------- today's numbers

  /// "calories burned today", "how much did I burn".
  static CoachReply? burnedToday(String q, CoachData d) {
    if (!RegExp(
      r'(calories|kcal) (did i |have i |i )?(burn|burned|burnt) (today|so far)|how (much|many calories) (did|have) i (burn|burned|burnt)|burned today|burnt today|total burn',
    ).hasMatch(q)) {
      return null;
    }
    final bmr = d.bmr;
    return CoachReply(
      'About ${n(d.burnedKcal)} kcal from activity today (${n(d.steps)} steps, '
      '${d.activeMinutes} active minutes${d.workoutsToday > 0 ? ', ${d.workoutsToday} workout' : ''}).'
      '${bmr != null ? ' Your body also uses about ${n(bmr)} kcal a day at rest, so the day\'s total is near ${n(bmr * d.now.hour / 24 + d.burnedKcal)} kcal so far.' : ''}',
      title: 'Calories burned today',
      topic: CoachTopic.steps,
      stats: [
        CoachStat('Activity', '${n(d.burnedKcal)} kcal'),
        CoachStat('Steps', n(d.steps)),
        CoachStat('Active', '${d.activeMinutes} min'),
      ],
      followUps: const ['Steps to go', 'Calories burned in 30 min walking'],
    );
  }

  /// "when did I last eat", "my last meal".
  static CoachReply? lastMeal(String q, CoachData d) {
    if (!RegExp(
      r'when (did|was) i (last )?(eat|ate|have food)|my last meal|last (meal|food|thing i ate)|time since (i )?(ate|last meal)|last time i ate',
    ).hasMatch(q)) {
      return null;
    }
    final seen = <String>{};
    final all =
        [
            for (final logs in d.recentLogs.values) ...logs,
            ...d.foodLogs,
          ].where((l) => seen.add(l.id)).toList()
          ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    if (all.isEmpty) {
      return const CoachReply(
        'Nothing logged in the last 7 days.',
        title: 'Last meal',
      );
    }
    final last = all.last;
    final mins = d.now.difference(last.loggedAt).inMinutes;
    final ago = mins < 60
        ? '$mins min ago'
        : '${mins ~/ 60} h ${mins % 60} min ago';
    final sameTime = all
        .where((l) => l.loggedAt.difference(last.loggedAt).inMinutes.abs() < 45)
        .toList();
    return CoachReply(
      'Your last log was ${last.mealSlot.label.toLowerCase()} at ${time(last.loggedAt)}'
      '${_day(last.loggedAt) == _day(d.now) ? '' : ' on ${date(last.loggedAt)}'}, $ago: '
      '${sameTime.map((l) => CoachFormat.short(l.foodName)).join(', ')} '
      '(${n(sameTime.fold<double>(0, (a, l) => a + l.calories))} kcal).'
      '${mins > 300 ? ' A long gap: a protein snack keeps energy steady.' : ''}',
      title: 'Last meal',
      topic: CoachTopic.calories,
      followUps: const ['What did I eat today?', 'What should I eat?'],
    );
  }

  /// Fibre in a log entry, from the food list.
  static double fibreOf(FoodLogEntry l, Map<String, FoodItem> foods) {
    final f = foods[l.foodId];
    return f == null ? 0 : f.fiberG * l.servings;
  }

  /// "how much fibre today".
  static CoachReply? fibre(String q, CoachData d) {
    if (!RegExp(r'fib(er|re)').hasMatch(q) ||
        RegExp(r'foods?|rich|high fib|sources?').hasMatch(q)) {
      return null;
    }
    final foods = {for (final f in d.foods) f.id: f};
    final eaten = d.foodLogs.fold<double>(0, (a, l) => a + fibreOf(l, foods));
    const target = 30.0;
    return CoachReply(
      '${CoachFormat.d1(eaten)} g fibre today of about ${n(target)} g a day. '
      '${eaten < target ? 'Add vegetables, fruit, dal, oats or matta rice; they also keep you full.' : 'Great, that helps digestion and fullness.'}',
      title: 'Fibre today',
      topic: CoachTopic.carbs,
      stats: [
        CoachStat('Eaten', '${CoachFormat.d1(eaten)} g'),
        CoachStat('Aim', '${n(target)} g'),
      ],
      followUps: const ['High fibre foods', 'What did I eat today?'],
    );
  }

  /// "how far did I walk", "km today".
  static CoachReply? distance(String q, CoachData d) {
    if (!RegExp(
      r'how (far|many (km|kilomet\w*|miles))|distance (today|walked)|km (did i|today)|kilomet\w* today',
    ).hasMatch(q)) {
      return null;
    }
    final stride = (d.heightCm ?? 170) / 100 * 0.414;
    final km = d.steps * stride / 1000;
    final goalKm = d.stepGoal * stride / 1000;
    return CoachReply(
      'About ${CoachFormat.d1(km)} km today from ${n(d.steps)} steps, of ${CoachFormat.d1(goalKm)} km for your step goal.',
      title: 'Distance today',
      topic: CoachTopic.steps,
      stats: [
        CoachStat('Walked', '${CoachFormat.d1(km)} km'),
        CoachStat('Goal', '${CoachFormat.d1(goalKm)} km'),
      ],
      followUps: const ['Steps to go', 'Calories burned today'],
    );
  }

  /// "my macros today", "macro split".
  static CoachReply? macros(String q, CoachData d) {
    if (!RegExp(r'\bmacros?\b|macro (split|breakdown)|protein carbs (and )?fat')
        .hasMatch(q)) {
      return null;
    }
    String line(String name, double eaten, double target) =>
        '• $name: ${n(eaten)} of ${n(target)} g (${target <= 0 ? 0 : (eaten / target * 100).round()}%)';
    final kcalFrom = d.proteinEaten * 4 + d.carbsEaten * 4 + d.fatEaten * 9;
    String pct(double kcal) =>
        kcalFrom <= 0 ? '0' : '${(kcal / kcalFrom * 100).round()}';
    return CoachReply(
      [
        line('Protein', d.proteinEaten, d.proteinTarget),
        line('Carbs', d.carbsEaten, d.carbsTarget),
        line('Fat', d.fatEaten, d.fatTarget),
        'Of your calories so far: protein ${pct(d.proteinEaten * 4)}%, carbs ${pct(d.carbsEaten * 4)}%, fat ${pct(d.fatEaten * 9)}%.',
      ].join('\n'),
      title: 'Macros today',
      topic: CoachTopic.protein,
      stats: [
        CoachStat('Protein', '${n(d.proteinEaten)} g'),
        CoachStat('Carbs', '${n(d.carbsEaten)} g'),
        CoachStat('Fat', '${n(d.fatEaten)} g'),
      ],
      followUps: const ['What am I short on?', 'High protein foods'],
    );
  }

  /// "ideal weight for my height", "healthy weight".
  static CoachReply? idealWeight(String q, CoachData d) {
    if (!RegExp(
      r'ideal weight|healthy weight|how much should i weigh|right weight|normal weight|perfect weight',
    ).hasMatch(q)) {
      return null;
    }
    final h = d.heightCm;
    if (h == null || h <= 0) {
      return const CoachReply(
        'Add your height in Edit profile and I can work it out.',
        title: 'Healthy weight',
      );
    }
    final m2 = math.pow(h / 100, 2);
    final low = 18.5 * m2;
    final high = 22.9 * m2;
    final w = d.weightKg;
    return CoachReply(
      'At ${n(h)} cm a healthy weight is about ${n(low)} to ${n(high)} kg (BMI 18.5 to 23, the cut-offs for South Asians).'
      '${w == null
          ? ''
          : w > high
          ? ' You are ${CoachFormat.d1(w - high)} kg above that range.'
          : w < low
          ? ' You are ${CoachFormat.d1(low - w)} kg below that range.'
          : ' You are in that range now.'}'
      ' Muscle weighs more, so lifters can sit a little higher and still be lean.',
      title: 'Healthy weight',
      topic: CoachTopic.body,
      stats: [
        CoachStat('Range', '${n(low)}–${n(high)} kg'),
        if (w != null) CoachStat('Now', '${CoachFormat.d1(w)} kg'),
      ],
      followUps: const ['How long to my goal?', 'My weight trend'],
    );
  }
}
