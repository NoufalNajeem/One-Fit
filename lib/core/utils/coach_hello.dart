import '../models/fitness_models.dart';
import '../models/cycle_models.dart';
import 'coach_skills.dart';
import 'coach_wellbeing.dart';
import 'cycle_calculator.dart';

/// The page Kai's bubble is on, so it talks about that page.
enum CoachPage { today, nutrition, workouts, cycle, profile }

/// One line Kai says in its bubble, and the question it asks the chat when
/// tapped (null just opens the chat).
class CoachTip {
  const CoachTip(this.text, {this.ask});

  final String text;
  final String? ask;
}

/// What Kai, the assistant, says beside the robot: a greeting with its name,
/// then nudges from today's numbers and a few tips. Pure, so it is
/// unit-tested.
abstract final class CoachHello {
  /// The assistant's name: "kai" is "hand" in Malayalam, a helping hand.
  static const botName = 'Kai';

  static String _first(String name) => name.trim().split(RegExp(r'\s+')).first;

  static CoachTip greeting({required String name, required int hour}) {
    final first = _first(name);
    final to = first.isEmpty ? '' : ', $first';
    final hello = hour < 5
        ? 'Up late$to? I\'m $botName 😴'
        : hour < 12
        ? 'Good morning$to! I\'m $botName ☀️'
        : hour < 17
        ? 'Good afternoon$to! I\'m $botName 👋'
        : 'Good evening$to! I\'m $botName 🌙';
    return CoachTip(hello);
  }

  static const _extras = [
    CoachTip('Try: "calories in 2 chapati" ✨', ask: 'Calories in 2 chapati'),
    CoachTip(
      'Tip: protein at every meal keeps you full 🥚',
      ask: 'How much protein should I eat?',
    ),
    CoachTip('Try: "puttu vs appam" ✨', ask: 'Puttu vs appam'),
    CoachTip(
      'Tip: a 10 minute walk after meals helps 🚶',
      ask: 'Walk after meals',
    ),
    CoachTip(
      'Try: "log 2 eggs for breakfast" ✨',
      ask: 'Log 2 eggs for breakfast',
    ),
    CoachTip(
      'Ask me: "what did I eat yesterday?" 🍽️',
      ask: 'What did I eat yesterday?',
    ),
  ];

  /// Tips for the other pages, so each page's bubble talks about that
  /// page.
  static const _pageExtras = <CoachPage, List<CoachTip>>{
    CoachPage.nutrition: [
      CoachTip('Try: "calories in 2 chapati" ✨', ask: 'Calories in 2 chapati'),
      CoachTip('Try: "puttu vs appam" ✨', ask: 'Puttu vs appam'),
      CoachTip(
        'Try: "log 2 eggs for breakfast" ✨',
        ask: 'Log 2 eggs for breakfast',
      ),
      CoachTip(
        'Ask me: "what did I eat yesterday?" 🍽️',
        ask: 'What did I eat yesterday?',
      ),
      CoachTip(
        'Tip: protein at every meal keeps you full 🥚',
        ask: 'How much protein should I eat?',
      ),
      CoachTip('Need a light snack idea? 🍎', ask: 'Low calorie snacks'),
    ],
    CoachPage.workouts: [
      CoachTip(
        'What to train today? Ask me 💪',
        ask: 'What should I train today?',
      ),
      CoachTip('See your best lifts 🏆', ask: 'My best lifts'),
      CoachTip('How was your week? 📈', ask: 'This week'),
      CoachTip('Warm up first. It protects your joints 🔥'),
      CoachTip(
        'Tip: a 10 minute walk after meals helps 🚶',
        ask: 'Calories burned in 30 min walking',
      ),
    ],
    CoachPage.cycle: [
      CoachTip('Cramps? I have relief tips 🌸', ask: 'Period cramps relief'),
      CoachTip(
        'When is my next period? Ask me 📅',
        ask: 'When is my next period?',
      ),
      CoachTip(
        'Foods that help on period days 🍌',
        ask: 'What to eat on my period?',
      ),
      CoachTip('PMS or mood swings? Ask me 💭', ask: 'PMS and mood swings'),
      CoachTip(
        'Which phase am I in? Ask me 🔄',
        ask: 'What phase of my cycle am I in?',
      ),
      CoachTip(
        'Irregular periods or PCOS? I can help 🌸',
        ask: 'PCOS and irregular periods',
      ),
      CoachTip(
        'When to see a doctor about periods 🩺',
        ask: 'When to see a doctor about periods',
      ),
      CoachTip('Tap a day to log flow and how you feel ✍️'),
    ],
    CoachPage.profile: [
      CoachTip('Check your weight trend 📉', ask: 'My weight trend'),
      CoachTip('How long to your goal? Ask me 🎯', ask: 'How long to my goal?'),
      CoachTip(
        'Your BMI and calories, explained 📋',
        ask: 'My BMI and calories',
      ),
      CoachTip('A weekly photo shows change the scale misses 📸'),
    ],
  };

  /// A tip for where the person is in the cycle. Pure, so tested.
  static List<CoachTip> phaseTips(CyclePhase? phase) => switch (phase) {
    CyclePhase.menstrual => const [
      CoachTip(
        'Iron helps on period days: ragi, spinach, dates 🌿',
        ask: 'What to eat on my period?',
      ),
      CoachTip(
        'Gentle walks or yoga can ease cramps 🧘',
        ask: 'Exercise on my period',
      ),
    ],
    CyclePhase.follicular => const [
      CoachTip(
        'Energy is rising. A good phase for strength 💪',
        ask: 'What phase of my cycle am I in?',
      ),
    ],
    CyclePhase.ovulatory => const [
      CoachTip(
        'Energy peaks around ovulation. Push a little 🏋️',
        ask: 'When do I ovulate?',
      ),
    ],
    CyclePhase.luteal => const [
      CoachTip(
        'Cravings or bloating? Banana, curd, less salt 🍌',
        ask: 'PMS and mood swings',
      ),
      CoachTip(
        'Before your period, lighter sessions are fine 🌙',
        ask: 'Exercise on my period',
      ),
    ],
    null => const [],
  };

  /// The greeting first, then what matters now. [day] picks which extra
  /// tips come along, so they change from day to day.
  static List<CoachTip> tips({
    required String name,
    required int hour,
    required double kcalLeft,
    required double proteinLeft,
    required bool anyFoodLogged,
    required int waterMl,
    required int waterGoalMl,
    required int steps,
    required int stepGoal,
    int? sleepMinutes,
    String? todayPlan,
    int workoutsToday = 0,
    int day = 0,
    bool female = false,
    CycleSettings? cycleSettings,
    CycleStatus? cycle,
    DateTime? today,
    CoachPage page = CoachPage.today,
  }) {
    // Late at night Kai only says good night, on every page.
    final night = CoachBedtime.lines(name, hour);
    if (CoachBedtime.isLate(hour)) {
      return [
        for (var i = 0; i < night.length; i++)
          () {
            final l = night[(i + day) % night.length];
            return CoachTip(l.text, ask: l.ask);
          }(),
      ];
    }
    final cycleLine = CoachCycle.tip(
      female: female,
      settings: cycleSettings,
      status: cycle,
      today: today ?? DateTime(2000),
    );
    final n = CoachFormat.n;
    final meal = switch (MealSlot.forHour(hour)) {
      MealSlot.breakfast => 'breakfast',
      MealSlot.lunch => 'lunch',
      MealSlot.snack => 'snack',
      MealSlot.dinner => 'dinner',
    };
    const all = CoachPage.values;
    const t = CoachPage.today;
    const food = {CoachPage.today, CoachPage.nutrition};
    const move = {CoachPage.today, CoachPage.workouts};
    final lines = <(CoachTip, Set<CoachPage>)>[
      (greeting(name: name, hour: hour), const {t}),
      for (final l in night) (CoachTip(l.text, ask: l.ask), all.toSet()),
      if (cycleLine != null)
        (
          CoachTip(cycleLine.text, ask: cycleLine.ask),
          const {CoachPage.today, CoachPage.cycle, CoachPage.profile},
        ),
      if (!anyFoodLogged && hour >= 8)
        (
          CoachTip(
            'Log your $meal 🍳 I\'ll do the maths',
            ask: 'What should I eat?',
          ),
          food,
        )
      else if (kcalLeft > 150)
        (
          CoachTip('${n(kcalLeft)} kcal left today', ask: 'Plan my next meal'),
          food,
        )
      else if (kcalLeft < -100)
        (
          CoachTip(
            '${n(-kcalLeft)} kcal over. A walk helps 🚶',
            ask: 'Steps to burn ${n(-kcalLeft)} kcal',
          ),
          {...food, CoachPage.workouts},
        ),
      if (anyFoodLogged && proteinLeft > 20)
        (
          CoachTip(
            '${n(proteinLeft)} g protein to go. Need ideas? 🥚',
            ask: 'High protein foods',
          ),
          food,
        ),
      if (waterGoalMl > 0 && waterMl < waterGoalMl)
        (
          CoachTip(
            'Drink a glass of water 💧 ${n(waterMl)} of ${n(waterGoalMl)} ml',
            ask: 'How much water?',
          ),
          food,
        ),
      if (stepGoal > 0 && steps >= stepGoal)
        (
          CoachTip('Step goal done! ${n(steps)} steps 🎉', ask: 'Steps today'),
          move,
        )
      else if (stepGoal > 0)
        (
          CoachTip(
            '${n(steps)} steps. ${n(stepGoal - steps)} to go 💪',
            ask: 'Steps to go',
          ),
          move,
        ),
      if (workoutsToday > 0)
        (
          const CoachTip(
            'Workout done today. Nice work 🔥',
            ask: 'Last workout',
          ),
          move,
        )
      else if (todayPlan != null)
        (
          CoachTip(
            'Today is $todayPlan day 💪 Ready?',
            ask: 'What should I train today?',
          ),
          move,
        ),
      if (hour < 12 && sleepMinutes != null && sleepMinutes > 0)
        (
          CoachTip(
            'You slept ${sleepMinutes ~/ 60} h ${sleepMinutes % 60} min 😴',
            ask: 'Sleep last night',
          ),
          const {CoachPage.today, CoachPage.profile},
        ),
      if (hour >= 19)
        (
          const CoachTip(
            'Check your daily summary 📋',
            ask: 'Today\'s summary',
          ),
          food,
        ),
    ];
    if (page == CoachPage.cycle) {
      // The Cycle tab only talks about periods: today's cycle line, a tip
      // for the phase, then period topics (changing from day to day).
      final extras = _pageExtras[CoachPage.cycle]!;
      return [
        if (cycleLine != null) CoachTip(cycleLine.text, ask: cycleLine.ask),
        ...phaseTips(cycleSettings?.enabled ?? false ? cycle?.phase : null),
        for (var i = 0; i < extras.length; i++)
          extras[(day + i) % extras.length],
      ];
    }
    if (page == CoachPage.today) {
      return [
        for (final (tip, _) in lines) tip,
        _extras[day % _extras.length],
        _extras[(day + 3) % _extras.length],
        const CoachTip('Ask me anything. I work offline ✨'),
      ];
    }
    final extras = _pageExtras[page] ?? const <CoachTip>[];
    return [
      for (final (tip, pages) in lines)
        if (pages.contains(page)) tip,
      // Two of the page's tips, changing from day to day.
      if (extras.isNotEmpty) extras[day % extras.length],
      if (extras.length > 1) extras[(day + 1) % extras.length],
      const CoachTip('Ask me anything. I work offline ✨'),
    ];
  }
}
