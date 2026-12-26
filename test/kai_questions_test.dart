import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/kai_fixture.dart';

/// Kai's question bank: 105 everyday questions (English, Manglish, typos)
/// and what each answer must contain. Every one must be understood: none
/// may fall back to "Not sure" or the "What I can do" list unless asked.
void main() {
  final d = KaiFixture().data();

  // (question, text that must appear in the title or the answer)
  const bank = <(String, String)>[
    // Kai itself
    ('hi', "I'm Kai, your Fit One coach"),
    ('what is your name', "Hi, I'm Kai"),
    ('who are you', 'helping hand'),
    ('are you a bot', "I'm Kai"),
    ('what can you do', 'What I can do'),
    ('thanks', 'Any time'),
    // Today
    ("today's summary", 'Here is your day so far'),
    ('how am i doing today', 'Here is your day so far'),
    ('calories left', '1,360 kcal left'),
    ('how much protein today', '105 g to go'),
    ('carbs today', 'Carbs: 88 of 245 g'),
    ('fat today', 'Fat: 23 of 59 g'),
    ('my macros', 'Macros today'),
    ('how much water today', '1,350 of 2,800 ml'),
    ('steps today', '4,762 to go'),
    ('how far did i walk', 'Distance today'),
    ('calories burned today', 'Calories burned today'),
    ('how much fibre today', 'Fibre today'),
    ('when did i last eat', 'White Rice, Meen Curry'),
    ('am i on track', 'You are short on'),
    // Food diary
    (
      'what did i eat today',
      '8:40 AM  Eggs ×1.5: 233 kcal, P 18.9 g, C 2 g, F 16 g, fibre 0 g',
    ),
    ('what did i eat yesterday', 'What you ate yesterday'),
    ('my breakfast today', 'What you ate for breakfast today'),
    ('what did i eat for lunch yesterday', 'Vegetable Biryani: 420 kcal'),
    ('show my food log', 'Lunch: 370 kcal'),
    ('how many eggs did i eat this week', 'About 9 eggs'),
    ('what did i eat 2 days ago', 'Malabar Parotta ×2'),
    ('biggest meal', 'Biggest meal: Breakfast'),
    ('fattiest food today', 'Fattiest meal'),
    ('what am i short on', 'You are short on'),
    ('what am i overdoing', 'Nothing is over target'),
    ('how much protein did i eat yesterday', 'Protein'),
    // Food look-ups
    ('calories in puttu', 'Rice Puttu'),
    ('calories in 2 chapati', '228 kcal'),
    ('protein in 150g chicken breast', 'Chicken breast'),
    ('is porotta healthy', 'Malabar Parotta'),
    ('puttu vs appam', 'pick Appam'),
    ('which is better oats or rice', 'Oats vs Rice'),
    ('high protein foods', 'High-protein foods'),
    ('high protein veg foods', 'Vegetarian high-protein foods'),
    ('vegan protein sources', 'Tofu'),
    ('snacks under 200 kcal', 'Snacks under 200 kcal'),
    ('low carb kerala breakfast', 'Kerala low-carb breakfast foods'),
    ('high fibre foods', 'High-fibre foods'),
    ('low calorie snacks', 'Low-calorie snacks'),
    ('plan my dinner', 'Dinner idea'),
    // Logging
    ('log 2 chapati for dinner', 'to dinner: 228 kcal'),
    ('i ate 3 eggs', '1.5 × 2 large eggs'),
    ('add 500 ml water', 'Log 500 ml of water'),
    ('drank 2 glasses of water', 'Log 500 ml of water'),
    ('my weight is 74.2', 'Save 74.2 kg'),
    ('i weigh 165 lbs', 'Save 74.8 kg'),
    // Workouts
    ('last week workouts', 'Barbell Bench Press - Medium Grip: 4 × 8 @ 60 kg'),
    ('workouts this week', 'Mon 21 Dec, 7:30 AM: Legs (1 h 2 min, 10 sets'),
    ('what did i train yesterday', 'Wide-Grip Lat Pulldown: 4 × 10 @ 50 kg'),
    ('how long did i train this week', '2 workouts this week: 1 h 50 min'),
    ('which muscles did i train this week', 'Not trained yet: shoulders, core'),
    ('when did i last train legs', 'You last trained legs 3 days ago'),
    ('how many days since my last workout', 'Pull yesterday'),
    ('last workout', 'Pull, yesterday'),
    ('my best lifts', 'Barbell Squat: 70 kg × 6'),
    ('last time i did bench press', '4 sets of 60 kg × 8'),
    ('my bench press progress', 'Best set: 60 kg × 8'),
    ('what should i train today', 'Your plan for today is Legs'),
    ('how to do a lat pulldown', 'Wide-Grip Lat Pulldown'),
    ('how to do bench press', 'Barbell Bench Press - Medium Grip'),
    ('chest workout', 'Chest exercises'),
    ('biceps exercises with dumbbells', 'Dumbbell Bicep Curl'),
    ('home leg exercises', 'Bodyweight Squat'),
    ('alternative to bench press', 'Dumbbell Bench Press'),
    // Heart, sleep, body
    ('heart rate', 'Lowest: 56 bpm at 3:10 AM'),
    ('what is my current heart rate', 'Latest 74 bpm at 12:50 PM'),
    ('lowest heart rate today', 'Lowest 56 bpm at 3:10 AM.'),
    ('highest heart rate today', 'Highest 121 bpm at 11:15 AM.'),
    ('heart rate during workout', 'Heart rate in workouts'),
    ('resting heart rate', 'Resting 60 bpm'),
    ('how did i sleep', '6 h 52 min'),
    ('my bmi', 'BMI 25.8'),
    ('my bmr and maintenance calories', 'Maintenance'),
    ('ideal weight for my height', '53 to 66 kg'),
    ('how long to my goal', 'about 10 weeks'),
    ('my weight trend', 'Weight trend'),
    // Numbers
    ('1rm 80 kg x 5', '91.7 kg'),
    ('calories burned in 30 min running', 'Calories burned'),
    ('45 minutes badminton calories', 'badminton'),
    ('burn off a porotta', 'Burn it off'),
    ('steps to burn 300 kcal', 'About 7,000 steps'),
    ('75 kg in lbs', '165.3 lb'),
    ('5 ft 7 in cm', '170 cm'),
    ('bmi for 80 kg 175 cm', 'BMI 26.1'),
    // Know-how
    ('how much protein should i eat', 'How much protein'),
    ('is creatine safe', 'Creatine'),
    ('is rice at night bad', 'Rice and weight'),
    ('what to eat before workout', 'Before a workout'),
    ('how to lose belly fat', 'Belly fat'),
    ('push pull legs or full body', 'Training split'),
    ('i have knee pain when squatting', 'Pain while training'),
    ('tips for diabetes', 'Diabetes'),
    ('its raining, home workout?', 'Rainy day workout'),
    ('why does my weight go up and down', 'Why the scale jumps'),
    // Manglish and typos
    ('innu ethra kalori kazhichu', '1,360 kcal left'),
    ('protien today', '105 g to go'),
    ('innale enthu kazhichu', 'Yesterday'),
    ('vellam kudichu 500 ml', 'Log 500 ml of water'),
    ('bhaaram 74', 'Save 74 kg'),
  ];

  test('the bank has over 100 questions', () {
    expect(bank.length, greaterThanOrEqualTo(100));
    expect(
      bank.map((b) => b.$1).toSet().length,
      bank.length,
      reason: 'no duplicates',
    );
  });

  for (final (question, expected) in bank) {
    test('Kai answers: $question', () {
      final r = CoachEngine.answer(question, d);
      final all =
          '${r.title ?? ''}\n${r.text}\n${r.stats.map((s) => '${s.label} ${s.value}').join('\n')}';
      expect(all, contains(expected));
      expect(r.title, isNot('Not sure'));
      if (question != 'what can you do') {
        expect(r.title, isNot('What I can do'));
      }
    });
  }
}
