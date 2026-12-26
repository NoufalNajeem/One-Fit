/// General fitness, nutrition and app know-how for the assistant. Short,
/// conservative answers based on common guidance (WHO activity guidelines,
/// sports nutrition position stands); never medical advice.
class CoachFact {
  const CoachFact({
    required this.id,
    required this.keywords,
    required this.title,
    required this.text,
    this.followUps = const [],
  });

  final String id;

  /// Phrases that point to this fact (lower case). The longest match wins.
  final List<String> keywords;
  final String title;
  final String text;
  final List<String> followUps;
}

abstract final class CoachKnowledge {
  /// The fact a question is about, or null. Prefers the longest phrase that
  /// appears, so "protein powder" beats "protein".
  static CoachFact? find(String question, List<CoachFact> facts) {
    final q = ' ${question.toLowerCase()} ';
    CoachFact? best;
    var bestLen = 0;
    for (final f in facts) {
      for (final k in f.keywords) {
        // A keyword starts at a word ("rain" is not in "train").
        if (k.length > bestLen &&
            RegExp('(^|[^a-z])${RegExp.escape(k.trim())}').hasMatch(q)) {
          best = f;
          bestLen = k.length;
        }
      }
    }
    return best;
  }

  static const facts = <CoachFact>[
    CoachFact(
      id: 'protein_need',
      keywords: [
        'how much protein should',
        'protein per kg',
        'protein do i need',
        'how much protein do',
        'daily protein',
        'protein requirement',
      ],
      title: 'How much protein',
      text:
          'For building or keeping muscle, about 1.6 to 2.2 g per kg of body '
          'weight a day works for most people; while losing fat, aim for the '
          'upper end. Spread it over 3 to 5 meals of 20 to 40 g. Your Fit One '
          'target already uses your weight and goal.',
      followUps: ['Protein today', 'Kerala protein foods'],
    ),
    CoachFact(
      id: 'kerala_protein',
      keywords: [
        'kerala protein',
        'veg protein',
        'vegetarian protein',
        'protein foods',
        'protein source',
        'cheap protein',
      ],
      title: 'Everyday protein foods',
      text:
          'Good everyday sources: eggs (6 g each), chicken breast (31 g per '
          '100 g), fish like mathi or ayala (20 g per 100 g), curd and moru, '
          'paneer (18 g per 100 g), kadala and cherupayar (8 to 9 g per cup '
          'cooked), soya chunks (about 50 g per 100 g dry), and whey (about '
          '24 g per scoop). Pairing a cereal with a pulse (puttu with kadala, '
          'idli with sambar) gives complete protein.',
      followUps: ['What should I eat?'],
    ),
    CoachFact(
      id: 'whey',
      keywords: ['whey', 'protein powder', 'protein shake', 'supplement'],
      title: 'Whey protein',
      text:
          'Whey is just a convenient food: one scoop gives about 24 g protein '
          'for around 120 kcal. It is not needed if you reach your protein '
          'from food. Pick a brand with third-party testing, and check with a '
          'doctor if you have kidney problems.',
      followUps: ['How much protein should I eat?'],
    ),
    CoachFact(
      id: 'creatine',
      keywords: ['creatine'],
      title: 'Creatine',
      text:
          'Creatine monohydrate is the most studied supplement for strength: '
          '3 to 5 g a day, any time, every day (no loading needed). It can add '
          '1 to 2 kg of water weight in muscle. Drink enough water, and ask a '
          'doctor first if you have kidney disease.',
    ),
    CoachFact(
      id: 'fat_loss',
      keywords: [
        'lose fat',
        'fat loss',
        'lose weight fast',
        'how to lose weight',
        'reduce weight',
        'weight loss tips',
        'burn fat',
      ],
      title: 'Losing fat',
      text:
          'Fat loss comes from eating a little less than you burn, steadily. '
          'Aim to lose about 0.5 to 1% of your body weight a week: keep '
          'protein high, lift weights 2 to 4 times a week to keep muscle, walk '
          'daily, sleep 7 to 9 hours and log your food. Crash diets lose '
          'muscle and come back.',
      followUps: ['How long to my goal?', 'What am I short on?'],
    ),
    CoachFact(
      id: 'muscle_gain',
      keywords: [
        'gain muscle',
        'build muscle',
        'muscle gain',
        'bulk',
        'get bigger',
        'gain weight',
      ],
      title: 'Building muscle',
      text:
          'Train each muscle about twice a week with 10 to 20 hard sets, add '
          'a little weight or a rep over time (progressive overload), eat a '
          'small surplus of 200 to 400 kcal, get 1.6 to 2.2 g protein per kg '
          'and sleep well. Expect about 0.25 to 0.5 kg gain a week.',
      followUps: ['What should I train today?'],
    ),
    CoachFact(
      id: 'spot_reduction',
      keywords: [
        'belly fat',
        'spot reduc',
        'lose belly',
        'tummy',
        'stomach fat',
      ],
      title: 'Belly fat',
      text:
          'You cannot burn fat from one spot with crunches. Belly fat goes '
          'down as overall body fat goes down: a steady calorie deficit, '
          'strength training, walking, good sleep and less sugar and alcohol. '
          'Core work makes the muscles stronger underneath.',
    ),
    CoachFact(
      id: 'cardio_vs_weights',
      keywords: [
        'cardio or',
        'cardio vs',
        'weights or cardio',
        'which is better',
      ],
      title: 'Cardio or weights',
      text:
          'Both. The WHO suggests at least 150 minutes of moderate activity '
          '(like brisk walking) a week plus strength training on 2 or more '
          'days. Weights keep and build muscle; cardio helps heart health and '
          'burns extra calories.',
    ),
    CoachFact(
      id: 'soreness',
      keywords: ['sore', 'doms', 'muscle pain', 'body pain after'],
      title: 'Sore muscles',
      text:
          'Soreness 1 to 3 days after a new or hard workout (DOMS) is normal. '
          'Light movement, a walk, sleep, protein and water help. Train a '
          'different muscle or go lighter. Sharp pain, swelling or pain in a '
          'joint is not normal: rest it and see a doctor if it lasts.',
    ),
    CoachFact(
      id: 'rest_days',
      keywords: [
        'rest day',
        'how often should i train',
        'train every day',
        'recovery',
      ],
      title: 'Rest and recovery',
      text:
          'Give a muscle about 48 hours before training it hard again. Three '
          'to five sessions a week is plenty for most people; walking and '
          'stretching are fine on rest days.',
    ),
    CoachFact(
      id: 'warmup',
      keywords: ['warm up', 'warmup', 'warm-up', 'before workout'],
      title: 'Warming up',
      text:
          'Spend 5 to 10 minutes moving: light cardio, arm and hip circles, '
          'then one or two light sets of your first exercise. Fit One can add '
          'a dynamic warm-up when you start a workout.',
    ),
    CoachFact(
      id: 'plateau',
      keywords: [
        'plateau',
        'stuck',
        'not losing',
        'no progress',
        'stopped losing',
      ],
      title: 'Plateau',
      text:
          'Weight goes up and down with water and salt, so judge by the '
          'weekly average over 2 to 3 weeks. If it is truly stuck: check your '
          'logging (oil, snacks, drinks), add 2,000 steps a day, or cut about '
          '100 to 200 kcal. Keep protein and lifting the same.',
      followUps: ['How long to my goal?'],
    ),
    CoachFact(
      id: 'sleep_tips',
      keywords: [
        'sleep better',
        'cant sleep',
        "can't sleep",
        'sleep tips',
        'insomnia',
      ],
      title: 'Better sleep',
      text:
          'Aim for 7 to 9 hours. Keep the same bed and wake time, stop caffeine '
          'after about 2 PM, dim screens an hour before bed, keep the room cool '
          'and dark, and avoid heavy meals late at night.',
    ),
    CoachFact(
      id: 'hydration',
      keywords: [
        'how much water should',
        'water should i drink',
        'hydration tips',
        'dehydrat',
      ],
      title: 'Water',
      text:
          'Your goal in Fit One comes from your weight and activity. A simple '
          'check: pale yellow urine means you are drinking enough. Drink more '
          'on hot Kerala days and when you sweat in the gym.',
      followUps: ['How much water?'],
    ),
    CoachFact(
      id: 'fasting',
      keywords: ['intermittent', 'fasting', '16:8', 'skip breakfast'],
      title: 'Intermittent fasting',
      text:
          'Fasting works only because it helps some people eat less overall; '
          'it is not better than an equal calorie diet. If it suits you, fine. '
          'People with diabetes, on medicines, pregnant or with a history of '
          'eating disorders should ask a doctor first.',
    ),
    CoachFact(
      id: 'sugar',
      keywords: ['sugar', 'sweet', 'diabet', 'blood sugar'],
      title: 'Sugar',
      text:
          'The WHO advises keeping added sugar under 10% of calories, ideally '
          'under 5% (about 25 g, 6 teaspoons). Tea with two spoons of sugar '
          'three times a day is already 30 g. If you have diabetes, follow '
          'your doctor; walking 10 to 15 minutes after meals helps blood sugar.',
    ),
    CoachFact(
      id: 'alcohol',
      keywords: ['alcohol', 'beer', 'liquor', 'whisky', 'whiskey'],
      title: 'Alcohol',
      text:
          'Alcohol has 7 kcal per gram, slows recovery and sleep, and often '
          'comes with fried snacks. A small peg of whisky is about 100 kcal, a '
          'pint of beer about 200. Less is better for both fat loss and muscle.',
    ),
    CoachFact(
      id: 'kerala_diet',
      keywords: [
        'kerala diet',
        'rice portion',
        'too much rice',
        'coconut oil',
        'kerala food',
        'sadya',
        'porotta',
        'parotta',
      ],
      title: 'Kerala food tips',
      text:
          'Keep the foods you love and adjust portions: half the rice and '
          'more thoran and fish curry; fish curry instead of fish fry; puttu '
          'with kadala or egg for protein; one teaspoon of coconut oil is '
          'about 40 kcal; porotta is about 300 kcal each, so have one, not '
          'three; choose moru over sweet drinks.',
      followUps: ['What should I eat?'],
    ),
    CoachFact(
      id: 'caffeine',
      keywords: [
        'coffee',
        'caffeine',
        'pre workout',
        'pre-workout',
        'black coffee',
      ],
      title: 'Coffee and pre-workout',
      text:
          'A cup of black coffee 30 to 60 minutes before training can help '
          'performance. Stay under about 400 mg caffeine a day (around 4 cups '
          'of filter coffee) and avoid it late in the day for good sleep.',
    ),
    CoachFact(
      id: 'steps_benefit',
      keywords: [
        'why walk',
        'benefit of walking',
        'how many steps should',
        '10000 steps',
      ],
      title: 'Steps',
      text:
          'Health benefits rise up to about 7,000 to 10,000 steps a day. '
          'Walking is the easiest way to burn extra calories without making '
          'you hungrier; a 10 to 15 minute walk after meals also helps blood '
          'sugar.',
      followUps: ['Steps to go'],
    ),
    CoachFact(
      id: 'rice_night',
      keywords: [
        'rice at night',
        'rice for dinner',
        'rice make me fat',
        'rice fattening',
        'rice is bad',
        'stop rice',
        'quit rice',
      ],
      title: 'Rice and weight',
      text:
          'Rice does not make you fat; eating more than you burn does, at any '
          'hour. Keep rice to one cup (about 200 kcal) a meal, fill half the '
          'plate with vegetables and add a protein like fish, egg, chicken or '
          'parippu. Matta rice has a little more fibre than white.',
      followUps: ['Calories in rice', 'Plan my dinner'],
    ),
    CoachFact(
      id: 'ghee',
      keywords: ['ghee', 'neyy', 'butter good'],
      title: 'Ghee',
      text:
          'A teaspoon of ghee is about 45 kcal, mostly saturated fat. A little '
          'for taste is fine; measure it, because a "little" often becomes '
          'three spoons.',
    ),
    CoachFact(
      id: 'eggs_cholesterol',
      keywords: [
        'egg yolk',
        'eggs cholesterol',
        'egg cholesterol',
        'how many eggs a day',
        'eggs a day',
        'eggs per day',
      ],
      title: 'Eggs and cholesterol',
      text:
          'For most healthy people 1 to 3 whole eggs a day is fine; food '
          'cholesterol matters less than saturated fat and fried food. The '
          'yolk holds half the protein and most vitamins. If your LDL is high, '
          'ask your doctor and use more egg whites.',
      followUps: ['Calories in egg', 'Eggs vs paneer'],
    ),
    CoachFact(
      id: 'pre_workout',
      keywords: [
        'eat before workout',
        'eat before gym',
        'pre workout meal',
        'pre-workout meal',
        'before gym food',
        'empty stomach workout',
      ],
      title: 'Before a workout',
      text:
          'Eat a normal meal 2 to 3 hours before, or a light snack 30 to 60 '
          'minutes before: a banana, toast with peanut butter, or curd with '
          'fruit. Training on an empty stomach is fine if you feel good.',
    ),
    CoachFact(
      id: 'post_workout',
      keywords: [
        'after workout',
        'post workout',
        'post-workout',
        'eat after gym',
        'after gym food',
        'anabolic window',
      ],
      title: 'After a workout',
      text:
          'Have a meal with 25 to 40 g protein within a few hours: eggs, '
          'chicken, fish, paneer, curd or a whey shake, with rice, chapati or '
          'fruit. There is no 30-minute window; the day\'s total protein '
          'matters most.',
      followUps: ['High protein foods'],
    ),
    CoachFact(
      id: 'split',
      keywords: [
        'workout split',
        'push pull legs',
        'ppl',
        'bro split',
        'how many days a week',
        'days a week should i',
        'training split',
      ],
      title: 'Training split',
      text:
          '3 days: full body each time. 4 days: upper and lower twice. 5 to 6 '
          'days: push, pull, legs. Train each muscle about twice a week; the '
          'split you can stick to is the best one.',
      followUps: ['What should I train today?'],
    ),
    CoachFact(
      id: 'beginner',
      keywords: [
        'beginner',
        'start gym',
        'new to gym',
        'first day gym',
        'just started gym',
        'starting gym',
      ],
      title: 'Starting out',
      text:
          'Start with 3 full-body days a week: a squat, a push (push-up or bench '
          'press), a pull (row or pulldown), a hinge (Romanian deadlift) and a '
          'plank, 2 to 3 sets of 8 to 12. Use light weights and learn the form; '
          'add a little each week. Soreness in the first two weeks is normal.',
      followUps: ['Chest workout', 'Back exercises for beginners'],
    ),
    CoachFact(
      id: 'pain',
      keywords: [
        'knee pain',
        'back pain',
        'lower back pain',
        'shoulder pain',
        'wrist pain',
        'elbow pain',
        'injury',
        'injured',
        'pain while',
        'hurts when',
      ],
      title: 'Pain while training',
      text:
          'Stop the exercise that hurts; sharp or joint pain is not normal '
          'soreness. Rest it, train other parts, and see a doctor or '
          'physiotherapist if it lasts more than a few days, swells or wakes '
          'you at night. Lighter weight and slower reps often fix form pain.',
    ),
    CoachFact(
      id: 'diabetes',
      keywords: [
        'diabetes',
        'diabetic',
        'sugar patient',
        'prediabetes',
        'hba1c',
      ],
      title: 'Diabetes',
      text:
          'Follow your doctor first. What generally helps: regular meals, rice '
          'and other carbs in measured portions with protein and vegetables, '
          'fewer sweets and sugary tea, a 10 to 15 minute walk after meals, '
          'strength training twice a week, and losing extra weight.',
    ),
    CoachFact(
      id: 'cholesterol',
      keywords: ['cholesterol', 'triglyceride', 'lipid', 'ldl', 'hdl'],
      title: 'Cholesterol',
      text:
          'More fibre (oats, dal, vegetables, fruit), fish twice a week, less '
          'fried food and fewer bakery snacks, regular exercise and weight '
          'loss all help. Follow your doctor and keep your checkups.',
    ),
    CoachFact(
      id: 'bp',
      keywords: [
        'blood pressure',
        'hypertension',
        'bp high',
        'high bp',
        'salt',
      ],
      title: 'Blood pressure',
      text:
          'Less salt (pickles, papadam, packet snacks, salted fish), more '
          'fruit and vegetables, regular walking, weight loss, less alcohol and '
          'good sleep help. Take medicines as prescribed and check with your '
          'doctor before heavy lifting.',
    ),
    CoachFact(
      id: 'cramps',
      keywords: ['cramp', 'cramps', 'electrolyte', 'muscle spasm'],
      title: 'Cramps',
      text:
          'Drink enough water, add a pinch of salt or have tender coconut water '
          'or ORS after heavy sweating, eat bananas and greens, and stretch the '
          'muscle gently. Frequent cramps are worth a doctor\'s check.',
    ),
    CoachFact(
      id: 'stretching',
      keywords: ['stretch', 'stretching', 'flexibility', 'mobility', 'stiff'],
      title: 'Stretching',
      text:
          'Before training, move rather than hold (leg swings, arm circles). '
          'After training or on rest days, hold easy stretches 20 to 30 seconds. '
          'Ten minutes a day, most days, improves flexibility in a few weeks.',
    ),
    CoachFact(
      id: 'cardio_amount',
      keywords: [
        'how much cardio',
        'cardio per week',
        'is walking enough',
        'walking enough',
        'how much exercise',
        'exercise per week',
      ],
      title: 'How much exercise',
      text:
          'The WHO advises 150 to 300 minutes of moderate activity a week (brisk '
          'walking counts) or 75 to 150 minutes of hard activity, plus strength '
          'training on 2 or more days. More steps help fat loss; lifting keeps '
          'the muscle.',
    ),
    CoachFact(
      id: 'deload',
      keywords: [
        'deload',
        'overtraining',
        'over training',
        'burnout',
        'always tired',
      ],
      title: 'Recovery and deload',
      text:
          'If lifts stall, sleep is poor and joints ache, take a lighter week: '
          'same exercises, half the sets, lighter weight. Most people need one '
          'every 6 to 10 weeks of hard training.',
    ),
    CoachFact(
      id: 'ramadan',
      keywords: ['ramadan', 'nombu', 'roza', 'iftar', 'suhoor', 'sehri'],
      title: 'Training in Ramadan',
      text:
          'Keep it lighter: train shortly before iftar (short session) or 1 to 2 '
          'hours after. At suhoor have protein (eggs, curd), slow carbs (oats, '
          'chapati) and water. Break the fast with dates and water, then a '
          'balanced meal instead of only fried snacks.',
    ),
    CoachFact(
      id: 'monsoon',
      keywords: [
        'rain',
        'raining',
        'monsoon',
        'mazha',
        'cannot go out',
        'can\'t go out',
      ],
      title: 'Rainy day workout',
      text:
          'Do a 20-minute home circuit: squats, push-ups, lunges, plank, glute '
          'bridges and mountain climbers, 40 seconds each, 3 rounds. Walking '
          'inside the house or on stairs also counts towards your steps.',
      followUps: ['Home leg exercises', 'Abs workout at home'],
    ),
    CoachFact(
      id: 'heat',
      keywords: [
        'hot weather',
        'too hot',
        'summer workout',
        'heat',
        'sweating a lot',
      ],
      title: 'Training in the heat',
      text:
          'Train early morning or after sunset, drink water before you are '
          'thirsty, add salt or ORS on very sweaty days, wear light clothes and '
          'stop if you feel dizzy or stop sweating. Indoor gyms with fans or AC '
          'are safer in Gulf summers.',
    ),
    CoachFact(
      id: 'age_40',
      keywords: [
        'over 40',
        'after 40',
        'age 40',
        'over 50',
        'older',
        'old age',
      ],
      title: 'Training after 40',
      text:
          'Lifting matters more with age: it keeps muscle and bone. Warm up '
          'longer, prefer controlled reps over very heavy singles, keep protein '
          'high, and get a checkup before starting if you have heart, BP or '
          'joint problems.',
    ),
    CoachFact(
      id: 'women_bulky',
      keywords: [
        'get bulky',
        'become bulky',
        'too muscular',
        'women lifting',
        'girls gym',
      ],
      title: 'Will lifting make me bulky?',
      text:
          'No. Building big muscle takes years of hard training and eating a '
          'surplus. Lifting with a calorie deficit gives the "toned" look: '
          'firmer muscle with less fat on top.',
    ),
    CoachFact(
      id: 'vitamins',
      keywords: [
        'vitamin d',
        'b12',
        'multivitamin',
        'supplements',
        'iron deficiency',
        'omega 3',
        'fish oil',
      ],
      title: 'Vitamins and supplements',
      text:
          'Food first. Vitamin D and B12 are commonly low in India (B12 more so '
          'in vegetarians); test before taking high doses. Fish twice a week '
          'covers omega-3 for most people. Creatine and whey are the only gym '
          'supplements with strong evidence.',
      followUps: ['Creatine', 'Whey protein'],
    ),
    CoachFact(
      id: 'scale',
      keywords: [
        'weight fluctuat',
        'weight went up',
        'weight go up',
        'weight goes up',
        'up and down',
        'weight changes every day',
        'gained weight overnight',
        'weigh myself',
        'scale going up',
        'water weight',
      ],
      title: 'Why the scale jumps',
      text:
          'Daily weight swings 0.5 to 2 kg with salt, carbs, water, toilet and '
          'hormones. Weigh in the morning after the toilet, 2 to 3 times a week, '
          'and watch the trend over 2 to 3 weeks, not single days.',
      followUps: ['My weight trend'],
    ),
    CoachFact(
      id: 'skinny_fat',
      keywords: ['skinny fat', 'skinnyfat', 'thin but belly'],
      title: 'Skinny fat',
      text:
          'Lift 3 to 4 times a week with progressive overload, eat around '
          'maintenance with high protein (1.6 to 2.2 g per kg), walk daily and '
          'sleep well. You will lose fat and gain muscle at the same time, '
          'slowly; judge by mirror and waist, not only the scale.',
    ),
    CoachFact(
      id: 'walk_after_meal',
      keywords: [
        'walk after food',
        'walk after eating',
        'after dinner walk',
        'walk after meal',
      ],
      title: 'Walking after meals',
      text:
          'A 10 to 15 minute easy walk after meals lowers the blood sugar rise '
          'and helps digestion. It also adds about 1,500 steps each time.',
    ),
    CoachFact(
      id: 'cheat_meal',
      keywords: [
        'cheat meal',
        'cheat day',
        'treat meal',
        'biryani once',
        'party food',
        'wedding food',
      ],
      title: 'Cheat meals',
      text:
          'One planned treat meal a week fits most plans; a whole cheat day can '
          'undo the week. Enjoy it, have protein first, skip the extra '
          'dessert, and get back to normal at the next meal. No need to starve '
          'the next day.',
    ),
    CoachFact(
      id: 'night_shift',
      keywords: [
        'night shift',
        'night duty',
        'sleep in the day',
        'work at night',
      ],
      title: 'Night shift',
      text:
          'Keep the same sleep block every day, dark and quiet (eye mask, '
          'earplugs). Eat your main meal before the shift, light protein snacks '
          'during it, and avoid caffeine in the last 6 hours before sleep.',
    ),
    CoachFact(
      id: 'tone',
      keywords: ['tone up', 'toned', 'get toned', 'firm up'],
      title: 'Getting toned',
      text:
          '"Toned" is muscle with less fat on top: lift weights 3 times a week, '
          'eat a small deficit with high protein, and walk daily.',
    ),
    CoachFact(
      id: 'fruits',
      keywords: [
        'fruit at night',
        'banana at night',
        'fruits fattening',
        'too much fruit',
        'fruit sugar',
      ],
      title: 'Fruit',
      text:
          'Whole fruit is fine any time, night included; its fibre and water '
          'fill you up. A banana is about 100 kcal; two or three fruits a day '
          'fit most diets. Juice is easier to overdo than whole fruit.',
    ),
  ];

  /// How to do things in the app.
  static const appHelp = <CoachFact>[
    CoachFact(
      id: 'help_log_food',
      keywords: [
        'how do i log food',
        'how to log food',
        'add food',
        'log a meal',
        'log meal',
      ],
      title: 'Logging food',
      text:
          'Nutrition > Food search: type the food (English or Manglish like '
          '"puttu", "meen curry"), tap it, set the amount (0.25, 1/4 or grams '
          'all work), pick the meal and tap Log food. Recent foods on the '
          'Daily log log again in one tap.',
    ),
    CoachFact(
      id: 'help_past_day',
      keywords: [
        'log yesterday',
        'add yesterday',
        'past day',
        'forgot to log',
        'another day',
        'old date',
        'log for yesterday',
      ],
      title: 'Logging for another day',
      text:
          'In the food sheet choose Yesterday or Other day before Log food. Or '
          'use the arrows at the top of the Daily log to go to that day; '
          'anything you add there goes to that day. Tap the date to see your '
          'food log history.',
    ),
    CoachFact(
      id: 'help_edit_food',
      keywords: [
        'edit food',
        'delete food',
        'remove food',
        'change amount',
        'wrong food',
      ],
      title: 'Changing a logged food',
      text:
          'Open the meal on the Daily log and tap the food to change the '
          'amount, meal or day, or delete it. Swiping it left also deletes it, '
          'with Undo.',
    ),
    CoachFact(
      id: 'help_routine',
      keywords: [
        'create routine',
        'new routine',
        'edit routine',
        'make a routine',
        'reorder exercise',
      ],
      title: 'Routines',
      text:
          'Workouts > New routine: name it, pick days and exercises, Save. Tap a '
          'routine to open it: drag the handles to change the order, or tap '
          'the pencil to edit. Start begins the workout.',
    ),
    CoachFact(
      id: 'help_health_connect',
      keywords: [
        'health connect',
        'watch',
        'smartwatch',
        'band',
        'sync',
        'noise',
      ],
      title: 'Watch and Health Connect',
      text:
          'Profile > Settings > Watch and devices: turn on Health Connect and '
          'allow steps, heart rate and sleep. Your watch app (for example '
          'Noise) must also share to Health Connect. Fit One checks every 5 '
          'minutes while open; Sync now checks at once.',
    ),
    CoachFact(
      id: 'help_reminders',
      keywords: ['reminder', 'notification', 'alert', 'not getting'],
      title: 'Reminders',
      text:
          'Profile > Settings > Reminders sets water and move reminders and '
          'the 10 PM daily summary. If they do not arrive, use "Reminders not '
          'arriving?" there to allow notifications, exact alarms and no '
          'battery limits.',
    ),
  ];
}
