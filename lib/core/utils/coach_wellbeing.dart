import '../models/cycle_models.dart';
import 'coach_engine.dart';
import 'coach_records.dart';
import 'cycle_calculator.dart';
import 'cycle_reminders.dart';

/// Kai on periods: next period, late, cycle day and phase, cramps relief,
/// food and exercise on a period, ovulation, PMS, PCOS, reminders and when
/// to see a doctor. Uses the user's own cycle when tracking is on, general
/// advice otherwise. Pure; returns null when the question is not about
/// periods.
abstract final class CoachCycle {
  static const _followUps = [
    'When is my next period?',
    'Period cramps relief',
    'What to eat on my period?',
    'Exercise on my period',
  ];

  // "rest period" between sets, "time period" and periodisation are not
  // about periods.
  static final _notPeriod = RegExp(
    r'rest periods?|time periods?|waiting periods?|period of|periodi[sz]',
  );
  static final _periodWord = RegExp(
    r'\b(periods?|menstrua\w*|menses|my cycle|cycle (day|length|phase|tracker|tracking)|'
    r'menstrual|ovulat\w*|fertile|pms|pmdd|pcos|pcod|spotting|sanitary|pads?|tampons?|'
    r'period tracker)\b',
  );
  static final _cramps = RegExp(r'\bcramps?\b|\bcramping\b');
  static final _muscleCramp = RegExp(
    r'\b(leg|legs|calf|calves|foot|feet|muscle|hamstring|toe|toes|hand|night) cramps?|'
    r'cramps? (in|after|during) (my )?(leg|calf|run|running|workout|swim)',
  );

  /// Whether [q] is about periods for this user.
  static bool isAbout(String q, CoachData d) {
    if (_notPeriod.hasMatch(q) && !RegExp(r'\bmy periods?\b').hasMatch(q)) {
      return false;
    }
    if (_periodWord.hasMatch(q)) return true;
    // "cramps" alone means period cramps for someone tracking a cycle.
    return _cramps.hasMatch(q) &&
        !_muscleCramp.hasMatch(q) &&
        (d.cycleSettings?.enabled ?? false);
  }

  static CoachReply? answer(String q, CoachData d) {
    if (!isAbout(q, d)) return null;
    if (RegExp(r'remind|notif|alert|discreet|lock ?screen').hasMatch(q)) {
      return _reminders(d);
    }
    if (RegExp(
      r'doctor|gyn|heavy bleed|bleeding (a lot|too much|between)|clots?|'
      r'is (it|this|that) normal|normal\b|worr(y|ied)|abnormal|serious',
    ).hasMatch(q)) {
      return _doctor(d);
    }
    if (RegExp(r'pcos|pcod|irregular|not regular').hasMatch(q)) {
      return _irregular(d);
    }
    if (RegExp(r'ovulat|fertile|pregnan|conceive').hasMatch(q)) {
      return _ovulation(d);
    }
    if (RegExp(
      r'\blate\b|missed|delay|not (come|started|coming)|'
      r"(hasn't|has not|didn't|did not|haven't|have not) (come|started|got)",
    ).hasMatch(q)) {
      return _late(d);
    }
    if (RegExp(
      r'\b(started|starting|came|got my|ended|over|stopped|finished|log)\b',
    ).hasMatch(q)) {
      return _log(q, d);
    }
    if (RegExp(
      r'\b(eat|eating|food|foods|diet|drink|drinks|iron|craving|cravings|chocolate)\b',
    ).hasMatch(q)) {
      return _foods(d);
    }
    if (RegExp(
      r'\b(exercise|exercises|workout|workouts|train|training|gym|yoga|stretch\w*|'
      r'lift\w*|run|running|walk|move|moves|sport)\b',
    ).hasMatch(q)) {
      return _exercise(d);
    }
    if (RegExp(
      r'\b(cramps?|cramping|pain|painful|ache|aches|hurts?|relief|relieve|bloat\w*|'
      r'headache|tired|fatigue|mood|moods|swings?|pms|pmdd|nausea|symptoms?|back ?ache)\b',
    ).hasMatch(q)) {
      return _relief(d);
    }
    if (RegExp(
      r'\b(last|previous|history|how long|length|average|regular|past)\b',
    ).hasMatch(q)) {
      return _history(d);
    }
    if (RegExp(r'\b(phase|cycle day|day of|which day|what day)\b')
        .hasMatch(q)) {
      return _phase(d);
    }
    return _next(d);
  }

  // ------------------------------------------------------------ helpers

  static String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

  static CycleStatus? _status(CoachData d) =>
      (d.cycleSettings?.enabled ?? false) ? d.cycle : null;

  static const _openAction = CoachAction(
    CoachActionKind.openCycle,
    'Open cycle tracker',
  );
  static const _setUpAction = CoachAction(
    CoachActionKind.openCycle,
    'Set up cycle tracking',
  );
  static const _reliefAction = CoachAction(
    CoachActionKind.openReliefHub,
    'Open Pain relief hub',
  );

  /// When there is no cycle to talk about yet.
  static CoachReply _notSetUp(CoachData d, String about) {
    final on = d.cycleSettings?.enabled ?? false;
    return CoachReply(
      on
          ? 'I need the start date of your last period to $about. Add it in '
                'the cycle tracker (Add past period) and I\'ll take it from there.'
          : 'I don\'t know your cycle yet. Turn on cycle tracking (it takes '
                '30 seconds) and I\'ll $about, remind you 3 days before and on '
                'the day, and keep it all on this phone.',
      title: 'Cycle tracking',
      actions: [on ? _openAction : _setUpAction],
      followUps: const ['Period cramps relief', 'What to eat on my period?'],
    );
  }

  static String _window(CycleStatus s) => s.windowDays > 0
      ? ' (give or take ${_plural(s.windowDays, 'day')}, as your cycles vary)'
      : '';

  static List<CoachStat> _stats(CycleStatus s, DateTime today) => [
    CoachStat('Cycle day', '${s.day}'),
    CoachStat('Phase', s.late ? 'Late' : s.phase.label),
    CoachStat('Next period', CoachRecords.date(s.nextStart)),
  ];

  // ------------------------------------------------------------ answers

  static CoachReply _next(CoachData d) {
    final s = _status(d);
    if (s == null) return _notSetUp(d, 'predict your next period');
    final today = CycleCalculator.dateOnly(d.now);
    final until = s.daysUntil(today);
    final String text;
    if (s.onPeriod) {
      text =
          'You\'re on day ${s.periodDay} of your period. Go gentle today: '
          'warm water, a warm compress and light movement help. The next one '
          'is due around ${CoachRecords.date(s.nextStart)}${_window(s)}.';
    } else if (s.late) {
      text =
          'Your period is ${_plural(s.daysLate, 'day')} late (it was due '
          '${CoachRecords.date(s.nextStart)}). Stress, travel, poor sleep, '
          'illness or big weight changes can delay it. Log Day 1 when it '
          'starts; I never start a period for you.';
    } else if (until == 0) {
      text =
          'Your period is expected today${_window(s)}. Keep pads handy and '
          'log it when it starts.';
    } else {
      text =
          'Your next period is due ${CoachRecords.date(s.nextStart)}, in '
          '${_plural(until, 'day')}${_window(s)}. You\'re on cycle day '
          '${s.day}, ${s.phase.label.toLowerCase()} phase.';
    }
    return CoachReply(
      text,
      title: CycleCalculator.headline(s, today),
      stats: _stats(s, today),
      actions: const [_openAction],
      followUps: const [
        'Which cycle phase am I in?',
        'Period reminders',
        'Period cramps relief',
      ],
    );
  }

  static CoachReply _late(CoachData d) {
    final s = _status(d);
    if (s == null) return _notSetUp(d, 'tell you if your period is late');
    final today = CycleCalculator.dateOnly(d.now);
    if (!s.late) {
      final until = s.daysUntil(today);
      return CoachReply(
        s.onPeriod
            ? 'Not late: you\'re on day ${s.periodDay} of your period.'
            : until == 0
            ? 'Not late yet: it\'s expected today${_window(s)}.'
            : 'Not late. Your next period is due '
                  '${CoachRecords.date(s.nextStart)}, in '
                  '${_plural(until, 'day')}${_window(s)}.',
        title: 'Not late',
        stats: _stats(s, today),
        actions: const [_openAction],
        followUps: _followUps,
      );
    }
    return CoachReply(
      'Your period is ${_plural(s.daysLate, 'day')} late (due '
      '${CoachRecords.date(s.nextStart)}).\n'
      '• Stress, travel, poor sleep, illness, hard training or weight changes '
      'often delay a period by a few days.\n'
      '• If you could be pregnant, a home test from the day of the missed '
      'period is reliable.\n'
      '• See a doctor if it\'s more than a week late and keeps happening, or '
      'if you miss 3 in a row.\n'
      'When it starts, tap "Yes, it started today" in the cycle tracker.',
      title: '${_plural(s.daysLate, 'day')} late',
      stats: _stats(s, today),
      actions: const [_openAction],
      followUps: const [
        'When to see a doctor about periods?',
        'Irregular periods',
      ],
    );
  }

  static CoachReply _phase(CoachData d) {
    final s = _status(d);
    if (s == null) return _notSetUp(d, 'tell you your cycle day and phase');
    final today = CycleCalculator.dateOnly(d.now);
    final guide = d.cycleRelief?.guideFor(s.phase);
    final tip = guide == null ? null : adaptiveTrainingTip(guide, d.cycleToday);
    return CoachReply(
      'Cycle day ${s.day} of about ${s.cycleLength}: '
      '${s.late ? 'late, still the end of your last cycle' : '${s.phase.label.toLowerCase()} phase'}.'
      '${guide == null ? '' : '\n• ${guide.summary}\n• Training: $tip\n• Food: ${guide.nutrition}'}',
      title: s.late ? 'Late' : '${s.phase.label} phase',
      stats: _stats(s, today),
      actions: const [_openAction],
      followUps: const ['When is my next period?', 'Exercise on my period'],
    );
  }

  static CoachReply _relief(CoachData d) {
    final r = d.cycleRelief;
    final logged = d.cycleToday?.symptoms ?? const <CycleSymptom>{};
    final lines = <String>[
      if (logged.isNotEmpty)
        'You logged ${logged.map((s) => s.label.toLowerCase()).join(', ')} today. '
            'These help:',
      if (r == null) ...[
        '• A warm compress or hot water bottle on your tummy or lower back.',
        '• Warm drinks (ginger or jeera water) and plenty of water.',
        '• Gentle movement: child\'s pose, cat-cow, a 10 minute stroll.',
        '• Pain relief medicine as the label says, if it\'s safe for you.',
      ] else ...[
        for (final t in r.tips.take(4)) '• ${t.title}: ${t.text}',
        '• Moves: ${r.exercises.take(3).map((e) => e.name).join(', ')}.',
      ],
      'See a doctor if the pain stops your day or keeps getting worse.',
    ];
    return CoachReply(
      lines.join('\n'),
      title: 'Period pain relief',
      actions: const [_reliefAction],
      followUps: const [
        'What to eat on my period?',
        'Exercise on my period',
        'When to see a doctor about periods?',
      ],
    );
  }

  static CoachReply _foods(CoachData d) {
    final r = d.cycleRelief;
    final foods = r == null
        ? const [
            '• Warm ginger or jeera water: soothes cramps.',
            '• Cheera thoran with lemon: iron, and vitamin C to absorb it.',
            '• Banana: potassium and B6 for bloating.',
            '• Mathi (sardines): omega-3 that can ease cramps.',
            '• Curd and ragi: calcium.',
          ]
        : [
            for (final f in r.foods.where((f) => f.kerala).take(4))
              '• ${f.name}: ${f.why}',
            for (final f in r.foods.where((f) => !f.kerala).take(2))
              '• ${f.name}: ${f.why}',
          ];
    return CoachReply(
      'Foods that help on your period:\n${foods.join('\n')}\n'
      'Ease off very salty food and too much coffee if you feel bloated. '
      'Tap + Log in the relief hub to add any of these to your food log.',
      title: 'Food for your period',
      actions: const [_reliefAction],
      followUps: const ['Period cramps relief', 'Exercise on my period'],
    );
  }

  static CoachReply _exercise(CoachData d) {
    final s = _status(d);
    final r = d.cycleRelief;
    final guide = s == null || r == null ? null : r.guideFor(s.phase);
    final moves = r == null
        ? 'child\'s pose, cat-cow, knees-to-chest and an easy walk'
        : r.exercises.take(4).map((e) => e.name).join(', ');
    return CoachReply(
      'Yes, you can train on your period. Movement often eases cramps. '
      'Listen to your body: on heavy or painful days go lighter (walking, '
      'yoga, mobility); on good days train as normal.\n'
      '${guide == null ? '' : '• Today: ${adaptiveTrainingTip(guide, d.cycleToday)}\n'}'
      '• Relief moves with a guided video: $moves.',
      title: 'Exercise on your period',
      actions: const [_reliefAction],
      followUps: const ['Period cramps relief', 'Which cycle phase am I in?'],
    );
  }

  static CoachReply _ovulation(CoachData d) {
    final s = _status(d);
    const caveat =
        'This is an estimate from your dates, not a test, so please don\'t '
        'use it as birth control or to plan a pregnancy.';
    if (s == null) {
      return CoachReply(
        'Ovulation is usually about 14 days before the next period, so in a '
        '28 day cycle around day 14. $caveat',
        title: 'Ovulation',
        actions: const [_setUpAction],
        followUps: _followUps,
      );
    }
    final ovulation = CycleCalculator.addDays(
      s.nextStart,
      -CycleCalculator.lutealDays,
    );
    final today = CycleCalculator.dateOnly(d.now);
    final past = ovulation.isBefore(today);
    return CoachReply(
      'Estimated ovulation ${past ? 'was' : 'is'} around '
      '${CoachRecords.date(ovulation)} (about 14 days before your next '
      'period on ${CoachRecords.date(s.nextStart)}). $caveat',
      title: 'Ovulation estimate',
      stats: _stats(s, today),
      actions: const [_openAction],
      followUps: const [
        'When is my next period?',
        'Which cycle phase am I in?',
      ],
    );
  }

  static CoachReply _irregular(CoachData d) {
    final st = d.cycleSettings;
    final lengths = CycleCalculator.recentCycleLengths(d.cyclePeriods);
    return CoachReply(
      'Cycles from 21 to 35 days are common, and a few days\' change month '
      'to month is normal. With PCOS or irregular cycles:\n'
      '• Turn on "Irregular cycles" in cycle settings. I then predict from the '
      'average of your last 3 to 6 cycles and show a window of likely days.\n'
      '• Strength training, daily walks, enough protein and fibre, and good '
      'sleep help with PCOS.\n'
      '• See a doctor if cycles are often under 21 or over 35 days, or you '
      'miss 3 in a row.'
      '${lengths.isEmpty ? '' : '\nYour recent cycles: ${lengths.join(', ')} days.'}'
      '${st != null && st.enabled ? '\nIrregular mode is ${st.irregular ? 'on' : 'off'}.' : ''}',
      title: 'Irregular cycles and PCOS',
      actions: [st != null && st.enabled ? _openAction : _setUpAction],
      followUps: const [
        'When to see a doctor about periods?',
        'When is my next period?',
      ],
    );
  }

  static CoachReply _history(CoachData d) {
    final s = _status(d);
    if (s == null) return _notSetUp(d, 'track your cycle history');
    final lengths = CycleCalculator.recentCycleLengths(d.cyclePeriods);
    final avg = lengths.isEmpty
        ? null
        : (lengths.reduce((a, b) => a + b) / lengths.length).round();
    final today = CycleCalculator.dateOnly(d.now);
    return CoachReply(
      'Last period started ${CoachRecords.date(s.lastStart)}. '
      '${lengths.isEmpty ? 'Log a couple more periods and I\'ll show your real cycle length. Using ${s.cycleLength} days for now.' : 'Your last cycles: ${lengths.join(', ')} days (average $avg).'} '
      'Periods last about ${_plural(s.periodLength, 'day')}.',
      title: 'Your cycle',
      stats: [
        ...(_stats(s, today)),
        CoachStat('Cycle length', '${s.cycleLength} days'),
      ],
      actions: const [_openAction],
      followUps: const ['When is my next period?', 'Irregular periods'],
    );
  }

  static CoachReply _log(String q, CoachData d) {
    final ended = RegExp(r'\b(ended|over|stopped|finished)\b').hasMatch(q);
    final on = d.cycleSettings?.enabled ?? false;
    return CoachReply(
      on
          ? ended
                ? 'Open the cycle tracker and tap "My period ended today". I\'ll '
                      'use it for your next prediction.'
                : 'Open the cycle tracker and tap "Log today" (or "Yes, it '
                      'started today"). Pick Light, Medium or Heavy flow to start '
                      'Day 1; Spotting doesn\'t reset your cycle.'
          : 'Turn on cycle tracking first, then log the day your period started. '
                'You can add past periods too.',
      title: ended ? 'Period ended' : 'Log your period',
      actions: [on ? _openAction : _setUpAction],
      followUps: const ['When is my next period?', 'Period cramps relief'],
    );
  }

  static CoachReply _reminders(CoachData d) {
    final st = d.cycleSettings;
    if (st == null || !st.enabled) {
      return CoachReply(
        'Once cycle tracking is on, I remind you 3 days before your period (you '
        'can pick 1 to 7 days) and on the expected day, at '
        '${CycleReminders.hour} AM. Discreet mode keeps the word "period" off '
        'your lock screen, and you can write your own text for it.',
        title: 'Period reminders',
        actions: const [_setUpAction],
        followUps: const ['When is my next period?'],
      );
    }
    final s = _status(d);
    final lines = [
      '• ${st.daysBefore} ${st.daysBefore == 1 ? 'day' : 'days'} before: ${st.notifyBefore ? 'on' : 'off'}'
          '${st.notifyBefore && s != null ? ' (${CoachRecords.date(s.alertDate)}, ${CycleReminders.hour} AM)' : ''}',
      '• On the expected day: ${st.notifyExpected ? 'on' : 'off'}'
          '${st.notifyExpected && s != null ? ' (${CoachRecords.date(s.nextStart)}, ${CycleReminders.hour} AM)' : ''}',
      '• Discreet: ${st.discreet ? 'on. The notification just says "${st.discreetTitle}"' : 'off. The notification says "Period expected"'}.',
    ];
    return CoachReply(
      'Your period reminders:\n${lines.join('\n')}\n'
      'Change them in Profile > Settings > Menstrual cycle.',
      title: 'Period reminders',
      actions: const [_openAction],
      followUps: const ['When is my next period?'],
    );
  }

  static CoachReply _doctor(CoachData d) {
    final s = _status(d);
    final flag =
        s != null && CycleCalculator.worthAskingDoctor(s, d.cyclePeriods);
    final signs =
        d.cycleRelief?.seeDoctor ??
        const [
          'Pain that stops your daily life or keeps getting worse.',
          'Very heavy bleeding or periods longer than 7 to 8 days.',
          'Cycles often under 21 or over 35 days, or more than a week late.',
          'Bleeding between periods, fever, or sudden severe pain.',
        ];
    return CoachReply(
      '${flag ? 'From your log, it\'s worth a chat with a doctor or gynaecologist.\n' : ''}'
      'See a doctor if you notice:\n'
      '${signs.map((s) => '• $s').join('\n')}\n'
      'Fit One gives general wellness tips, not medical advice.',
      title: 'When to see a doctor',
      followUps: const ['Period cramps relief', 'Irregular periods'],
    );
  }

  // ------------------------------------------------------------ Kai's bubble

  /// One bubble line about the cycle, or null. The offer to set up tracking
  /// goes to women only and only until they say Not now.
  static ({String text, String ask})? tip({
    required bool female,
    required CycleSettings? settings,
    required CycleStatus? status,
    required DateTime today,
  }) {
    final on = settings?.enabled ?? false;
    if (!on) {
      if (!female || (settings?.promptDismissed ?? false)) return null;
      return (
        text: 'Track your cycle? I\'ll remind you before your period 🌸',
        ask: 'Period reminders',
      );
    }
    final s = status;
    if (s == null) {
      // On, but no period known yet (turned on at setup).
      if (settings?.promptDismissed ?? false) return null;
      return (
        text: 'Add your last period date. I\'ll predict the next 🌸',
        ask: 'When is my next period?',
      );
    }
    final until = s.daysUntil(today);
    if (s.onPeriod) {
      return (
        text: 'Period day ${s.periodDay} 🌸 Go gentle, warm water helps',
        ask: 'Period cramps relief',
      );
    }
    if (s.late) {
      return (
        text:
            'Period ${_plural(s.daysLate, 'day')} late. Log it when it starts 🌸',
        ask: 'Is my period late?',
      );
    }
    if (until == 0) {
      return (
        text: 'Period expected today 🌸 Keep pads handy',
        ask: 'When is my next period?',
      );
    }
    if (until <= CycleCalculator.alertDaysBefore) {
      return (
        text: 'Period in ${_plural(until, 'day')} 🌸 Iron-rich food helps',
        ask: 'What to eat on my period?',
      );
    }
    return (
      text: 'Cycle day ${s.day}, ${s.phase.label.toLowerCase()} phase 🌸',
      ask: 'Which cycle phase am I in?',
    );
  }
}

/// Kai at bedtime: the 11 PM reminder, and good night lines while the app
/// is open late. Pure.
abstract final class CoachBedtime {
  /// Everyone gets a bedtime reminder at this hour (no setting).
  static const hour = 23;

  /// Wind-down lines start an hour before.
  static const windDownHour = 22;

  /// Late night runs until this hour of the morning.
  static const lateUntil = 4;

  /// Notification id for the nightly reminder.
  static const notificationId = 808;

  static const _notes = [
    'Phone down, lights off. Good night 🌙',
    'Sleep is when muscles recover. Good night 💤',
    '7 to 9 hours keeps cravings and stress down. Sleep well 🌙',
    'Big day tomorrow? Rest now. Good night 😴',
    'Same bedtime every night makes mornings easier. GN 🌙',
    'You did enough today. Time to rest 💤',
    'Screens off for better sleep. Good night 🌙',
  ];

  /// Title and body of the 11 PM reminder; [day] (day of the year) rotates
  /// the body.
  static ({String title, String body}) notification(int day) =>
      (title: 'Time to sleep 😴', body: _notes[day % _notes.length]);

  /// Next 11 PM after [now]: tonight, or tomorrow when it's already past.
  static DateTime nextAt(DateTime now) {
    final tonight = DateTime(now.year, now.month, now.day, hour);
    return tonight.isAfter(now)
        ? tonight
        : DateTime(now.year, now.month, now.day + 1, hour);
  }

  static bool isLate(int h) => h >= hour || h < lateUntil;
  static bool isWindDown(int h) => h == windDownHour;

  static String _to(String name) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty || first == 'Athlete' ? '' : ', $first';
  }

  /// What Kai says in its bubble at [h], or an empty list in the day.
  static List<({String text, String? ask})> lines(String name, int h) {
    final to = _to(name);
    if (isLate(h)) {
      // Short: the ticker shows one line.
      return [
        (text: 'Time to sleep$to 😴 GN!', ask: null),
        (text: 'Phone down, lights off 🌙', ask: null),
        (text: 'Muscles grow in sleep 💤', ask: 'Sleep tips'),
        (text: 'Sleep 7 to 9 hours. GN 🌙', ask: null),
        (text: 'Still up? Rest now 😴', ask: null),
      ];
    }
    if (isWindDown(h)) {
      return [(text: 'Wind down soon$to. Bed by 11 😴', ask: 'Sleep tips')];
    }
    return const [];
  }

  static final _asks = RegExp(
    r'(sleep|bedtime|bed time|good night) remind\w*|remind\w* .*(sleep|bed)|'
    r'what time (should|do) i (sleep|go to bed)|when should i (sleep|go to bed)|'
    r'\bbedtime\b|time to sleep',
  );

  /// "Sleep reminder", "what time should I sleep", "bedtime".
  static CoachReply? answer(String q, CoachData d) {
    if (!_asks.hasMatch(q)) return null;
    final h = d.now.hour;
    return CoachReply(
      '${isLate(h) ? 'Right now 😴 It\'s late, so put the phone down and sleep.\n' : ''}'
      'I remind everyone to sleep at 11 PM, every night. Aim for 7 to 9 hours '
      'and the same bedtime each day: it helps recovery, mood and appetite. '
      'Stop caffeine 6 hours before bed and keep the room dark and cool.',
      title: 'Bedtime',
      followUps: const ['Sleep tips', 'Sleep last night'],
    );
  }
}
