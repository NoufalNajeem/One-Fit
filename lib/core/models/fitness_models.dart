import 'package:intl/intl.dart';

import 'diet_models.dart';

enum BiologicalSex {
  male('Male'),
  female('Female'),
  preferNotToSay('Prefer not to say');

  const BiologicalSex(this.label);
  final String label;
}

enum UnitSystem {
  metric('Metric (kg, cm, ml)'),
  imperial('Imperial (lb, ft/in, fl oz)');

  const UnitSystem(this.label);
  final String label;
}

enum ActivityLevel {
  sedentary('Sedentary', 'Desk job, little exercise', 1.2),
  light('Lightly active', '1–3 light workouts a week', 1.375),
  moderate('Moderately active', '3–5 workouts a week', 1.55),
  veryActive('Very active', '6–7 intense sessions a week', 1.725),
  athlete('Athlete', 'Physical job plus daily training', 1.9);

  const ActivityLevel(this.label, this.description, this.multiplier);
  final String label;
  final String description;
  final double multiplier;
}

enum GoalType {
  lose('Lose weight', 'Calorie deficit, steady weight loss'),
  fatLoss(
    'Lose fat, keep muscle',
    'Smaller deficit, high protein, lift weights',
  ),
  maintain('Maintain weight', 'Fuel steady energy and performance'),
  gain('Gain muscle', 'Small surplus, high protein, lift weights'),
  weightGain('Gain weight', 'Bigger surplus, for underweight or hard gainers');

  const GoalType(this.label, this.subtitle);
  final String label;
  final String subtitle;

  /// Lose weight or Lose fat: eats below maintenance, goal weight below.
  bool get losing => this == lose || this == fatLoss;

  /// Gain muscle or Gain weight: eats above maintenance, goal weight above.
  bool get gaining => this == gain || this == weightGain;

  /// Strength training is part of the plan (keeping or building muscle).
  bool get lifting => this == fatLoss || this == gain;

  /// Short words for summaries ("Lose fat", "Gain weight").
  String get short => switch (this) {
    lose => 'Lose weight',
    fatLoss => 'Lose fat',
    maintain => 'Maintain',
    gain => 'Gain muscle',
    weightGain => 'Gain weight',
  };
}

/// Body-composition focus chosen in the Recomp tab. Changes protein targets and
/// training advice; calories still come from [GoalType] and [GoalPace].
enum BodyGoal {
  cut('Lose fat, keep muscle', 'Steady deficit, high protein, lift heavy'),
  recomp(
    'Skinny-fat to muscular',
    'Maintenance calories, high protein, progressive lifting',
  ),
  leanBulk(
    'Build muscle, stay lean',
    'Small surplus, high protein, progressive lifting',
  );

  const BodyGoal(this.label, this.subtitle);
  final String label;
  final String subtitle;
}

enum GoalPace {
  mild('Mild (0.25 kg/wk)', 250),
  moderate('Moderate (0.5 kg/wk)', 500),
  steady('Capped intense (max 25% cut)', 650);

  const GoalPace(this.label, this.kcalDelta);
  final String label;

  /// Daily calories below (lose) or above (gain) maintenance.
  final int kcalDelta;

  /// Paces that make sense for [goal]. Gaining muscle stops at 0.5 kg a week:
  /// a bigger surplus mostly adds fat, so the fast option is lose-only.
  /// Lose fat stops at 0.5 kg a week too: a smaller deficit keeps muscle.
  /// Gain weight may go faster (+0.75 kg a week) for underweight people.
  static List<GoalPace> optionsFor(GoalType goal) => switch (goal) {
    GoalType.lose || GoalType.weightGain => values,
    GoalType.fatLoss ||
    GoalType.gain => const [GoalPace.mild, GoalPace.moderate],
    GoalType.maintain => const [],
  };

  /// [pace] made valid for [goal] (a "fast" gain becomes moderate).
  static GoalPace fitFor(GoalType goal, GoalPace pace) =>
      goal == GoalType.maintain || optionsFor(goal).contains(pace)
      ? pace
      : GoalPace.moderate;

  /// What the chip says for [goal]: deficit words for losing, surplus words
  /// for gaining.
  String labelFor(GoalType goal) => switch ((goal, this)) {
    (GoalType.gain, GoalPace.mild) => 'Lean gain (+0.25 kg/wk)',
    (GoalType.gain, _) => 'Steady gain (+0.5 kg/wk)',
    (GoalType.weightGain, GoalPace.mild) => 'Gentle (+0.25 kg/wk)',
    (GoalType.weightGain, GoalPace.moderate) => 'Steady (+0.5 kg/wk)',
    (GoalType.weightGain, GoalPace.steady) => 'Faster (+0.75 kg/wk)',
    (_, GoalPace.mild) => 'Gentle (-0.25 kg/wk)',
    (_, GoalPace.moderate) => 'Moderate (-0.5 kg/wk)',
    (_, GoalPace.steady) => 'Faster (up to -0.75 kg/wk, capped)',
  };

  /// Daily calorie change actually used for [goal]: Gain muscle and Lose fat
  /// stop at 500, Gain weight goes to 750 on Faster.
  int kcalFor(GoalType goal) => switch (goal) {
    GoalType.gain || GoalType.fatLoss => kcalDelta > 500 ? 500 : kcalDelta,
    GoalType.weightGain => this == GoalPace.steady ? 750 : kcalDelta,
    GoalType.lose => kcalDelta,
    GoalType.maintain => 0,
  };
}

enum MealSlot {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snack('Snacks');

  const MealSlot(this.label);
  final String label;

  /// The meal for a time of day, Kerala and Indian style: breakfast 4 to
  /// 11 AM, lunch 11 AM to 4 PM, snack (evening tea) 4 to 7 PM, dinner 7 PM
  /// to midnight, and a late-night snack after midnight. The one rule the
  /// whole app uses.
  static MealSlot forHour(int hour) {
    if (hour < 4) return MealSlot.snack;
    if (hour < 11) return MealSlot.breakfast;
    if (hour < 16) return MealSlot.lunch;
    if (hour < 19) return MealSlot.snack;
    return MealSlot.dinner;
  }

  /// When this meal usually is, in words.
  String get window => switch (this) {
    MealSlot.breakfast => '4 AM to 11 AM',
    MealSlot.lunch => '11 AM to 4 PM',
    MealSlot.snack => '4 PM to 7 PM, or late at night',
    MealSlot.dinner => '7 PM to midnight',
  };

  /// The usual hour, saved as the time of a meal logged later.
  int get typicalHour => switch (this) {
    MealSlot.breakfast => 8,
    MealSlot.lunch => 13,
    MealSlot.snack => 17,
    MealSlot.dinner => 20,
  };

  /// The time to save with a log of [slot] on [day]: another day gets the
  /// meal's usual time; today keeps "now" for the current (or a later)
  /// meal, and the usual time for a meal already past (breakfast logged at
  /// 3 PM is saved at 8 AM), so the day's log reads in order. Pure, so
  /// tested.
  static DateTime logTime(MealSlot slot, DateTime day, DateTime now) {
    final usual = DateTime(
      day.year,
      day.month,
      day.day,
      slot.typicalHour,
      now.minute,
      now.second,
    );
    final today =
        day.year == now.year && day.month == now.month && day.day == now.day;
    if (!today) return usual;
    if (forHour(now.hour) == slot) return now;
    return usual.isBefore(now) ? usual : now;
  }
}

enum WorkoutCategory {
  gym('Gym'),
  home('Home / Bodyweight'),
  warmup('Warm-up'),
  cooldown('Cool-down'),
  cardio('Cardio');

  const WorkoutCategory(this.label);
  final String label;

  /// Categories that can be added to a day plan or custom routine.
  bool get isPlannable => this != warmup;
}

enum CuisinePreference {
  kerala('Kerala'),
  southIndian('South Indian'),
  northIndian('North Indian'),
  other('Other');

  const CuisinePreference(this.label);
  final String label;
}

enum OilLevel {
  light('Light (½ tsp)', -0.5),
  normal('Normal (1 tsp)', 0.0),
  rich('Rich (2 tsp)', 1.0);

  const OilLevel(this.label, this.tspDelta);
  final String label;
  final double tspDelta;
}

enum ProteinQuality {
  complete('Complete protein'),
  complementary('Complementary pair'),
  incomplete('Incomplete protein');

  const ProteinQuality(this.label);
  final String label;
}

enum MuscleGroup {
  chest('Chest'),
  back('Back'),
  legs('Legs'),
  shoulders('Shoulders'),
  arms('Arms'),
  core('Core'),
  fullBody('Full body');

  const MuscleGroup(this.label);
  final String label;
}

enum DifficultyLevel {
  beginner('Beginner'),
  intermediate('Intermediate'),
  advanced('Advanced');

  const DifficultyLevel(this.label);
  final String label;
}

class UserProfile {
  const UserProfile({
    required this.name,
    required this.birthYear,
    required this.sex,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goalType,
    this.goalPace = GoalPace.moderate,
    this.unitSystem = UnitSystem.metric,
    this.dailyStepGoal = 10000,
    this.idleAlertMinutes = 60,
    this.waterIntervalMinutes = 120,
    this.wakingStartHour = 9,
    this.wakingEndHour = 21,
    this.waterPresetsMl = const [150, 250, 500],
    this.waterRemindersEnabled = true,
    this.idleAlertsEnabled = true,
    this.dailySummaryEnabled = false,
    this.healthSyncEnabled = false,
    this.onboardingComplete = false,
    this.cuisinePreference = CuisinePreference.kerala,
    this.foodPattern,
    this.bodyGoal,
    this.measurementReminderEnabled = false,
    this.goalWeightKg,
    this.calorieAdjustmentKcal = 0,
    this.avatarFileName,
    this.birthDate,
  });

  final String name;
  final int birthYear;

  /// Date of birth (date only), asked at setup. Null for profiles made
  /// before it was asked; [birthYear] is kept in step with it.
  final DateTime? birthDate;
  final BiologicalSex sex;
  final double heightCm;
  final double weightKg;
  final ActivityLevel activityLevel;
  final GoalType goalType;
  final GoalPace goalPace;
  final UnitSystem unitSystem;
  final int dailyStepGoal;
  final int idleAlertMinutes;
  final int waterIntervalMinutes;
  final int wakingStartHour;
  final int wakingEndHour;
  final List<int> waterPresetsMl;
  final bool waterRemindersEnabled;
  final bool idleAlertsEnabled;
  final bool dailySummaryEnabled;
  final bool healthSyncEnabled;
  final bool onboardingComplete;
  final CuisinePreference cuisinePreference;

  /// What the person eats (vegetarian, eggetarian, non-veg, vegan). Null
  /// until asked, the first time Nutrition opens after setup.
  final DietPattern? foodPattern;

  /// What food lists and Kai follow: non-veg (everything) until chosen.
  DietPattern get eats => foodPattern ?? DietPattern.nonveg;

  /// Null until the user picks a body-composition goal in the Recomp tab.
  final BodyGoal? bodyGoal;

  /// Weekly Sunday-morning prompt to log weight and waist (opt-in).
  final bool measurementReminderEnabled;

  /// Target body weight for a lose or gain goal. Null for maintenance.
  final double? goalWeightKg;

  /// Weekly check-in tweak added to the daily calorie target (kcal, -400..+400).
  /// Reset to 0 whenever the goal changes.
  final int calorieAdjustmentKcal;

  /// File name of the profile picture in the private profile folder.
  final String? avatarFileName;

  int ageAtYear(int year) => (year - birthYear).clamp(13, 100);

  /// Exact age on [today] when the date of birth is known, else by year.
  int ageOn(DateTime today) {
    final b = birthDate;
    if (b == null) return ageAtYear(today.year);
    var years = today.year - b.year;
    if (today.month < b.month ||
        (today.month == b.month && today.day < b.day)) {
      years--;
    }
    return years.clamp(13, 100);
  }

  int get age => ageOn(DateTime.now());

  factory UserProfile.initial({int? currentYear}) {
    final yr = currentYear ?? DateTime.now().year;
    return UserProfile(
      name: 'Athlete',
      birthYear: yr - 28,
      sex: BiologicalSex.preferNotToSay,
      heightCm: 172,
      weightKg: 70,
      activityLevel: ActivityLevel.moderate,
      goalType: GoalType.maintain,
    );
  }

  UserProfile copyWith({
    String? name,
    int? birthYear,
    BiologicalSex? sex,
    double? heightCm,
    double? weightKg,
    ActivityLevel? activityLevel,
    GoalType? goalType,
    GoalPace? goalPace,
    UnitSystem? unitSystem,
    int? dailyStepGoal,
    int? idleAlertMinutes,
    int? waterIntervalMinutes,
    int? wakingStartHour,
    int? wakingEndHour,
    List<int>? waterPresetsMl,
    bool? waterRemindersEnabled,
    bool? idleAlertsEnabled,
    bool? dailySummaryEnabled,
    bool? healthSyncEnabled,
    bool? onboardingComplete,
    CuisinePreference? cuisinePreference,
    DietPattern? foodPattern,
    BodyGoal? bodyGoal,
    bool clearBodyGoal = false,
    bool? measurementReminderEnabled,
    double? goalWeightKg,
    bool clearGoalWeight = false,
    int? calorieAdjustmentKcal,
    String? avatarFileName,
    bool clearAvatar = false,
    DateTime? birthDate,
  }) {
    return UserProfile(
      name: name ?? this.name,
      birthYear: birthDate?.year ?? birthYear ?? this.birthYear,
      birthDate: birthDate ?? this.birthDate,
      sex: sex ?? this.sex,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      activityLevel: activityLevel ?? this.activityLevel,
      goalType: goalType ?? this.goalType,
      goalPace: goalPace ?? this.goalPace,
      unitSystem: unitSystem ?? this.unitSystem,
      dailyStepGoal: dailyStepGoal ?? this.dailyStepGoal,
      idleAlertMinutes: idleAlertMinutes ?? this.idleAlertMinutes,
      waterIntervalMinutes: waterIntervalMinutes ?? this.waterIntervalMinutes,
      wakingStartHour: wakingStartHour ?? this.wakingStartHour,
      wakingEndHour: wakingEndHour ?? this.wakingEndHour,
      waterPresetsMl: waterPresetsMl ?? this.waterPresetsMl,
      waterRemindersEnabled:
          waterRemindersEnabled ?? this.waterRemindersEnabled,
      idleAlertsEnabled: idleAlertsEnabled ?? this.idleAlertsEnabled,
      dailySummaryEnabled: dailySummaryEnabled ?? this.dailySummaryEnabled,
      healthSyncEnabled: healthSyncEnabled ?? this.healthSyncEnabled,
      onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      cuisinePreference: cuisinePreference ?? this.cuisinePreference,
      foodPattern: foodPattern ?? this.foodPattern,
      bodyGoal: clearBodyGoal ? null : (bodyGoal ?? this.bodyGoal),
      measurementReminderEnabled:
          measurementReminderEnabled ?? this.measurementReminderEnabled,
      goalWeightKg: clearGoalWeight
          ? null
          : (goalWeightKg ?? this.goalWeightKg),
      calorieAdjustmentKcal:
          calorieAdjustmentKcal ?? this.calorieAdjustmentKcal,
      avatarFileName: clearAvatar
          ? null
          : (avatarFileName ?? this.avatarFileName),
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'birthYear': birthYear,
    if (birthDate != null)
      'birthDate': DateFormat('yyyy-MM-dd').format(birthDate!),
    'sex': sex.name,
    'heightCm': heightCm,
    'weightKg': weightKg,
    'activityLevel': activityLevel.name,
    'goalType': goalType.name,
    'goalPace': goalPace.name,
    'unitSystem': unitSystem.name,
    'dailyStepGoal': dailyStepGoal,
    'idleAlertMinutes': idleAlertMinutes,
    'waterIntervalMinutes': waterIntervalMinutes,
    'wakingStartHour': wakingStartHour,
    'wakingEndHour': wakingEndHour,
    'waterPresetsMl': waterPresetsMl,
    'waterRemindersEnabled': waterRemindersEnabled,
    'idleAlertsEnabled': idleAlertsEnabled,
    'dailySummaryEnabled': dailySummaryEnabled,
    'healthSyncEnabled': healthSyncEnabled,
    'onboardingComplete': onboardingComplete,
    'cuisinePreference': cuisinePreference.name,
    'foodPattern': foodPattern?.name,
    'bodyGoal': bodyGoal?.name,
    'measurementReminderEnabled': measurementReminderEnabled,
    'goalWeightKg': goalWeightKg,
    'calorieAdjustmentKcal': calorieAdjustmentKcal,
    'avatarFileName': avatarFileName,
  };

  factory UserProfile.fromMap(Map<dynamic, dynamic> map, {int? currentYear}) {
    final nowYear = currentYear ?? DateTime.now().year;
    final legacyAge = (map['age'] as num?)?.toInt();
    final birthYear =
        (map['birthYear'] as num?)?.toInt() ??
        (legacyAge != null ? nowYear - legacyAge : nowYear - 28);
    final rawBirthDate = map['birthDate'] is String
        ? DateTime.tryParse(map['birthDate'] as String)
        : null;
    final birthDate = rawBirthDate == null
        ? null
        : DateTime(rawBirthDate.year, rawBirthDate.month, rawBirthDate.day);

    final rawSex = (map['sex'] ?? map['gender']) as String?;
    final sex = switch (rawSex) {
      'male' => BiologicalSex.male,
      'female' => BiologicalSex.female,
      _ => BiologicalSex.preferNotToSay,
    };

    final loaded = UserProfile(
      name: (map['name'] as String?) ?? 'Athlete',
      birthYear: birthDate?.year ?? birthYear,
      birthDate: birthDate,
      sex: sex,
      heightCm: (map['heightCm'] as num?)?.toDouble() ?? 172,
      weightKg: (map['weightKg'] as num?)?.toDouble() ?? 70,
      activityLevel: ActivityLevel.values.firstWhere(
        (a) => a.name == map['activityLevel'],
        orElse: () => ActivityLevel.moderate,
      ),
      goalType: GoalType.values.firstWhere(
        (g) => g.name == map['goalType'],
        orElse: () => GoalType.maintain,
      ),
      goalPace: GoalPace.values.firstWhere(
        (p) => p.name == map['goalPace'],
        orElse: () => GoalPace.moderate,
      ),
      unitSystem: UnitSystem.values.firstWhere(
        (u) => u.name == map['unitSystem'],
        orElse: () => UnitSystem.metric,
      ),
      dailyStepGoal: (map['dailyStepGoal'] as num?)?.toInt() ?? 10000,
      idleAlertMinutes: (map['idleAlertMinutes'] as num?)?.toInt() ?? 60,
      waterIntervalMinutes:
          (map['waterIntervalMinutes'] as num?)?.toInt() ?? 120,
      wakingStartHour: (map['wakingStartHour'] as num?)?.toInt() ?? 9,
      wakingEndHour: (map['wakingEndHour'] as num?)?.toInt() ?? 21,
      waterPresetsMl:
          (map['waterPresetsMl'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [150, 250, 500],
      waterRemindersEnabled: (map['waterRemindersEnabled'] as bool?) ?? true,
      idleAlertsEnabled: (map['idleAlertsEnabled'] as bool?) ?? true,
      dailySummaryEnabled: (map['dailySummaryEnabled'] as bool?) ?? false,
      healthSyncEnabled: (map['healthSyncEnabled'] as bool?) ?? false,
      onboardingComplete:
          (map['onboardingComplete'] as bool?) ??
          (map['onboardingCompleted'] as bool?) ??
          false,
      cuisinePreference: CuisinePreference.values.firstWhere(
        (c) => c.name == map['cuisinePreference'],
        orElse: () => CuisinePreference.kerala,
      ),
      foodPattern: DietPattern.values
          .where((p) => p.name == map['foodPattern'])
          .cast<DietPattern?>()
          .firstOrNull,
      bodyGoal: BodyGoal.values
          .where((g) => g.name == map['bodyGoal'])
          .cast<BodyGoal?>()
          .firstOrNull,
      measurementReminderEnabled:
          (map['measurementReminderEnabled'] as bool?) ?? false,
      goalWeightKg: (map['goalWeightKg'] as num?)?.toDouble(),
      calorieAdjustmentKcal:
          (map['calorieAdjustmentKcal'] as num?)?.toInt() ?? 0,
      avatarFileName: map['avatarFileName'] as String?,
    );
    // Before Lose fat existed, the Recomp "Lose fat, keep muscle" goal was
    // saved as Lose weight: it is Lose fat now.
    if (loaded.goalType == GoalType.lose && loaded.bodyGoal == BodyGoal.cut) {
      return loaded.copyWith(
        goalType: GoalType.fatLoss,
        goalPace: GoalPace.fitFor(GoalType.fatLoss, loaded.goalPace),
      );
    }
    return loaded;
  }
}

class FoodItem {
  const FoodItem({
    required this.id,
    required this.name,
    required this.category,
    required this.servingLabel,
    required this.servingGrams,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG = 0,
    required this.note,
    this.isCustom = false,
    this.approximate = false,
    this.proteinQuality = ProteinQuality.incomplete,
    this.supportsOilLevel = false,
    this.cuisine = 'general',
    this.aliases = const [],
  });

  final String id;
  final String name;
  final String category;
  final String servingLabel;
  final double servingGrams;
  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final String note;
  final bool isCustom;
  final bool approximate;
  final ProteinQuality proteinQuality;
  final bool supportsOilLevel;
  final String cuisine;
  final List<String> aliases;

  bool get isCompleteProtein => proteinQuality == ProteinQuality.complete;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'category': category,
    'servingLabel': servingLabel,
    'servingGrams': servingGrams,
    'calories': calories,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
    'fiberG': fiberG,
    'note': note,
    'isCustom': isCustom,
    'approximate': approximate,
    'isCompleteProtein': isCompleteProtein,
    'proteinQuality': proteinQuality.name,
    'supportsOilLevel': supportsOilLevel,
    'cuisine': cuisine,
    'aliases': aliases,
  };

  factory FoodItem.fromMap(Map<dynamic, dynamic> map) {
    final quality = ProteinQuality.values.firstWhere(
      (q) => q.name == map['proteinQuality'],
      orElse: () => (map['isCompleteProtein'] as bool?) == true
          ? ProteinQuality.complete
          : ProteinQuality.incomplete,
    );
    return FoodItem(
      id: map['id'] as String,
      name: map['name'] as String,
      category: (map['category'] as String?) ?? 'Whole foods',
      servingLabel: (map['servingLabel'] as String?) ?? '100 g',
      servingGrams: (map['servingGrams'] as num?)?.toDouble() ?? 100,
      calories: (map['calories'] as num).toDouble(),
      proteinG: (map['proteinG'] as num).toDouble(),
      carbsG: (map['carbsG'] as num).toDouble(),
      fatG: (map['fatG'] as num).toDouble(),
      fiberG: (map['fiberG'] as num?)?.toDouble() ?? 0,
      note: (map['note'] as String?) ?? '',
      isCustom: (map['isCustom'] as bool?) ?? false,
      approximate: (map['approximate'] as bool?) ?? false,
      proteinQuality: quality,
      supportsOilLevel: (map['supportsOilLevel'] as bool?) ?? false,
      cuisine: (map['cuisine'] as String?) ?? 'general',
      aliases: List<String>.from(map['aliases'] as List? ?? const []),
    );
  }
}

class DailyTip {
  const DailyTip({
    required this.id,
    required this.text,
    required this.goal,
    required this.contextTag,
  });

  final String id;
  final String text;
  final String goal; // lose | gain | maintain | all
  final String contextTag; // food | activity | sleep | kerala

  factory DailyTip.fromMap(Map<dynamic, dynamic> map) {
    return DailyTip(
      id: map['id'] as String,
      text: map['text'] as String,
      goal: (map['goal'] as String?) ?? 'all',
      contextTag: (map['context'] as String?) ?? 'food',
    );
  }
}

class FoodLogEntry {
  const FoodLogEntry({
    required this.id,
    required this.foodId,
    required this.foodName,
    required this.servingLabel,
    required this.mealSlot,
    required this.servings,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.loggedAt,
    this.oilLevel,
    this.proteinQuality = ProteinQuality.incomplete,
  });

  final String id;
  final String foodId;
  final String foodName;
  final String servingLabel;
  final MealSlot mealSlot;
  final double servings;
  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final DateTime loggedAt;
  final OilLevel? oilLevel;
  final ProteinQuality proteinQuality;

  bool get isCompleteProtein => proteinQuality == ProteinQuality.complete;

  FoodLogEntry copyWith({
    MealSlot? mealSlot,
    double? servings,
    double? calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
    DateTime? loggedAt,
    String? servingLabel,
    OilLevel? oilLevel,
  }) => FoodLogEntry(
    id: id,
    foodId: foodId,
    foodName: foodName,
    servingLabel: servingLabel ?? this.servingLabel,
    mealSlot: mealSlot ?? this.mealSlot,
    servings: servings ?? this.servings,
    calories: calories ?? this.calories,
    proteinG: proteinG ?? this.proteinG,
    carbsG: carbsG ?? this.carbsG,
    fatG: fatG ?? this.fatG,
    loggedAt: loggedAt ?? this.loggedAt,
    oilLevel: oilLevel ?? this.oilLevel,
    proteinQuality: proteinQuality,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'foodId': foodId,
    'foodName': foodName,
    'servingLabel': servingLabel,
    'mealSlot': mealSlot.name,
    'servings': servings,
    'calories': calories,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
    'loggedAt': loggedAt.toIso8601String(),
    if (oilLevel != null) 'oilLevel': oilLevel!.name,
    'proteinQuality': proteinQuality.name,
  };

  factory FoodLogEntry.fromMap(Map<dynamic, dynamic> map) {
    return FoodLogEntry(
      id: map['id'] as String,
      foodId: map['foodId'] as String,
      foodName: map['foodName'] as String,
      servingLabel: (map['servingLabel'] as String?) ?? '1 serving',
      mealSlot: MealSlot.values.firstWhere(
        (m) => m.name == map['mealSlot'],
        orElse: () => MealSlot.lunch,
      ),
      servings: (map['servings'] as num).toDouble(),
      calories: (map['calories'] as num).toDouble(),
      proteinG: (map['proteinG'] as num).toDouble(),
      carbsG: (map['carbsG'] as num).toDouble(),
      fatG: (map['fatG'] as num).toDouble(),
      loggedAt: DateTime.parse(map['loggedAt'] as String),
      oilLevel: map['oilLevel'] != null
          ? OilLevel.values.firstWhere(
              (o) => o.name == map['oilLevel'],
              orElse: () => OilLevel.normal,
            )
          : null,
      proteinQuality: ProteinQuality.values.firstWhere(
        (q) => q.name == map['proteinQuality'],
        orElse: () => ProteinQuality.incomplete,
      ),
    );
  }
}

class WaterLogEntry {
  const WaterLogEntry({
    required this.id,
    required this.amountMl,
    required this.loggedAt,
  });

  final String id;
  final int amountMl;
  final DateTime loggedAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'amountMl': amountMl,
    'loggedAt': loggedAt.toIso8601String(),
  };

  factory WaterLogEntry.fromMap(Map<dynamic, dynamic> map) {
    return WaterLogEntry(
      id: map['id'] as String,
      amountMl: (map['amountMl'] as num).toInt(),
      loggedAt: DateTime.parse(map['loggedAt'] as String),
    );
  }
}

class WeightEntry {
  const WeightEntry({
    required this.dateKey,
    required this.weightKg,
    required this.recordedAt,
  });

  final String dateKey;
  final double weightKg;
  final DateTime recordedAt;

  Map<String, dynamic> toMap() => {
    'dateKey': dateKey,
    'weightKg': weightKg,
    'recordedAt': recordedAt.toIso8601String(),
  };

  factory WeightEntry.fromMap(Map<dynamic, dynamic> map) {
    return WeightEntry(
      dateKey: map['dateKey'] as String,
      weightKg: (map['weightKg'] as num).toDouble(),
      recordedAt: DateTime.parse(map['recordedAt'] as String),
    );
  }
}

/// Tape measurements (cm) and optional body-fat estimate for one day.
class BodyMeasurement {
  const BodyMeasurement({
    required this.dateKey,
    required this.recordedAt,
    this.waistCm,
    this.neckCm,
    this.hipCm,
    this.chestCm,
    this.armCm,
    this.thighCm,
    this.bodyFatPct,
  });

  final String dateKey;
  final DateTime recordedAt;
  final double? waistCm;
  final double? neckCm;
  final double? hipCm;
  final double? chestCm;
  final double? armCm;
  final double? thighCm;

  /// Measured or estimated body fat percentage (0-100).
  final double? bodyFatPct;

  BodyMeasurement copyWith({
    double? waistCm,
    double? neckCm,
    double? hipCm,
    double? chestCm,
    double? armCm,
    double? thighCm,
    double? bodyFatPct,
  }) => BodyMeasurement(
    dateKey: dateKey,
    recordedAt: recordedAt,
    waistCm: waistCm ?? this.waistCm,
    neckCm: neckCm ?? this.neckCm,
    hipCm: hipCm ?? this.hipCm,
    chestCm: chestCm ?? this.chestCm,
    armCm: armCm ?? this.armCm,
    thighCm: thighCm ?? this.thighCm,
    bodyFatPct: bodyFatPct ?? this.bodyFatPct,
  );

  Map<String, dynamic> toMap() => {
    'dateKey': dateKey,
    'recordedAt': recordedAt.toIso8601String(),
    'waistCm': waistCm,
    'neckCm': neckCm,
    'hipCm': hipCm,
    'chestCm': chestCm,
    'armCm': armCm,
    'thighCm': thighCm,
    'bodyFatPct': bodyFatPct,
  };

  factory BodyMeasurement.fromMap(Map<dynamic, dynamic> map) {
    double? d(String k) => (map[k] as num?)?.toDouble();
    return BodyMeasurement(
      dateKey: map['dateKey'] as String,
      recordedAt: DateTime.parse(map['recordedAt'] as String),
      waistCm: d('waistCm'),
      neckCm: d('neckCm'),
      hipCm: d('hipCm'),
      chestCm: d('chestCm'),
      armCm: d('armCm'),
      thighCm: d('thighCm'),
      bodyFatPct: d('bodyFatPct'),
    );
  }
}

enum PhotoAngle {
  front('Front'),
  side('Side'),
  back('Back');

  const PhotoAngle(this.label);
  final String label;
}

/// Metadata for a progress photo. The image itself lives in the app's private
/// documents folder under [fileName]; it is never uploaded anywhere.
class ProgressPhoto {
  const ProgressPhoto({
    required this.id,
    required this.dateKey,
    required this.angle,
    required this.fileName,
    required this.recordedAt,
  });

  final String id;
  final String dateKey;
  final PhotoAngle angle;
  final String fileName;
  final DateTime recordedAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'dateKey': dateKey,
    'angle': angle.name,
    'fileName': fileName,
    'recordedAt': recordedAt.toIso8601String(),
  };

  factory ProgressPhoto.fromMap(Map<dynamic, dynamic> map) {
    return ProgressPhoto(
      id: map['id'] as String,
      dateKey: map['dateKey'] as String,
      angle: PhotoAngle.values.firstWhere(
        (a) => a.name == map['angle'],
        orElse: () => PhotoAngle.front,
      ),
      fileName: map['fileName'] as String,
      recordedAt: DateTime.parse(map['recordedAt'] as String),
    );
  }
}

class StepSnapshot {
  const StepSnapshot({
    required this.dateKey,
    required this.steps,
    required this.activeMinutes,
    required this.updatedAt,
    this.syncedFromHealth = false,
    this.activeMinutesEstimated = true,
    this.phoneSteps,
    this.healthSteps,
    this.manualSteps = 0,
    this.stepSource,
    this.healthSource,
    this.phoneAtHealthSync,
  });

  /// The phone's count when [healthSteps] was read; phone steps after that
  /// are added live on top of the Health count.
  final int? phoneAtHealthSync;

  /// The app the Health steps came from (e.g. "Noise").
  final String? healthSource;

  /// Steps counted by this phone's sensor today (null in older saves).
  final int? phoneSteps;

  /// Steps from Health Connect / Apple Health (the best single app).
  final int? healthSteps;

  /// Steps added by hand.
  final int manualSteps;

  /// Where [steps] came from, e.g. "Noise" or "Phone".
  final String? stepSource;

  final String dateKey;
  final int steps;
  final int activeMinutes;
  final DateTime updatedAt;
  final bool syncedFromHealth;
  final bool activeMinutesEstimated;

  StepSnapshot copyWith({
    int? steps,
    int? activeMinutes,
    DateTime? updatedAt,
    bool? syncedFromHealth,
    bool? activeMinutesEstimated,
  }) {
    return StepSnapshot(
      dateKey: dateKey,
      steps: steps ?? this.steps,
      activeMinutes: activeMinutes ?? this.activeMinutes,
      updatedAt: updatedAt ?? this.updatedAt,
      syncedFromHealth: syncedFromHealth ?? this.syncedFromHealth,
      activeMinutesEstimated:
          activeMinutesEstimated ?? this.activeMinutesEstimated,
    );
  }

  Map<String, dynamic> toMap() => {
    'dateKey': dateKey,
    'steps': steps,
    'activeMinutes': activeMinutes,
    'updatedAt': updatedAt.toIso8601String(),
    'syncedFromHealth': syncedFromHealth,
    'activeMinutesEstimated': activeMinutesEstimated,
    if (phoneSteps != null) 'phoneSteps': phoneSteps,
    if (healthSteps != null) 'healthSteps': healthSteps,
    if (manualSteps != 0) 'manualSteps': manualSteps,
    if (stepSource != null) 'stepSource': stepSource,
    if (healthSource != null) 'healthSource': healthSource,
    if (phoneAtHealthSync != null) 'phoneAtHealthSync': phoneAtHealthSync,
  };

  factory StepSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return StepSnapshot(
      dateKey: map['dateKey'] as String,
      steps: (map['steps'] as num?)?.toInt() ?? 0,
      activeMinutes: (map['activeMinutes'] as num?)?.toInt() ?? 0,
      updatedAt: map['updatedAt'] != null
          ? DateTime.parse(map['updatedAt'] as String)
          : DateTime.now(),
      syncedFromHealth: (map['syncedFromHealth'] as bool?) ?? false,
      activeMinutesEstimated: (map['activeMinutesEstimated'] as bool?) ?? true,
      phoneSteps: (map['phoneSteps'] as num?)?.toInt(),
      healthSteps: (map['healthSteps'] as num?)?.toInt(),
      manualSteps: (map['manualSteps'] as num?)?.toInt() ?? 0,
      stepSource: map['stepSource'] as String?,
      healthSource: map['healthSource'] as String?,
      phoneAtHealthSync: (map['phoneAtHealthSync'] as num?)?.toInt(),
    );
  }
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.category,
    required this.muscleGroup,
    required this.difficulty,
    required this.equipment,
    required this.defaultSets,
    required this.defaultReps,
    required this.restSeconds,
    required this.instructions,
    this.imageAssetPaths = const [],
    this.targetMuscles = const [],
  });

  final String id;
  final String name;
  final WorkoutCategory category;
  final MuscleGroup muscleGroup;
  final DifficultyLevel difficulty;
  final String equipment;
  final int defaultSets;
  final String defaultReps;
  final int restSeconds;
  final List<String> instructions;
  final List<String> imageAssetPaths;
  final List<MuscleGroup> targetMuscles;

  bool targetsAny(Set<MuscleGroup> muscles) {
    if (muscles.contains(muscleGroup) || muscleGroup == MuscleGroup.fullBody) {
      return true;
    }
    return targetMuscles.any(muscles.contains);
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'category': category.name,
    'muscleGroup': muscleGroup.name,
    'difficulty': difficulty.name,
    'equipment': equipment,
    'defaultSets': defaultSets,
    'defaultReps': defaultReps,
    'restSeconds': restSeconds,
    'instructions': instructions,
    'imageAssetPaths': imageAssetPaths,
    'targetMuscles': targetMuscles.map((m) => m.name).toList(),
  };

  /// True for exercises the person created themselves.
  bool get isCustom => id.startsWith('custom_ex_');

  factory Exercise.fromMap(Map<dynamic, dynamic> map) {
    final primaryMuscle = MuscleGroup.values.firstWhere(
      (m) => m.name == map['muscleGroup'],
      orElse: () => MuscleGroup.fullBody,
    );
    final rawTargets = map['targetMuscles'] as List?;
    final targets = rawTargets != null
        ? rawTargets
              .map(
                (m) => MuscleGroup.values.firstWhere(
                  (mg) => mg.name == m,
                  orElse: () => primaryMuscle,
                ),
              )
              .toList()
        : <MuscleGroup>[primaryMuscle];

    return Exercise(
      id: map['id'] as String,
      name: map['name'] as String,
      category: WorkoutCategory.values.firstWhere(
        (c) => c.name == map['category'],
        orElse: () => WorkoutCategory.gym,
      ),
      muscleGroup: primaryMuscle,
      difficulty: DifficultyLevel.values.firstWhere(
        (d) => d.name == map['difficulty'],
        orElse: () => DifficultyLevel.beginner,
      ),
      equipment: (map['equipment'] as String?) ?? 'Body only',
      defaultSets: (map['defaultSets'] as num?)?.toInt() ?? 3,
      defaultReps: (map['defaultReps'] as String?) ?? '10–12 reps',
      restSeconds: (map['restSeconds'] as num?)?.toInt() ?? 90,
      instructions: List<String>.from(map['instructions'] as List? ?? const []),
      imageAssetPaths: List<String>.from(
        map['imageAssetPaths'] as List? ?? const [],
      ),
      targetMuscles: targets,
    );
  }
}

enum SetType {
  working('Working'),
  warmup('Warm-up'),
  dropSet('Drop set'),
  failure('To failure');

  const SetType(this.label);
  final String label;
}

class PlannedExercise {
  const PlannedExercise({
    required this.exerciseId,
    this.targetSets = 3,
    this.targetRepsMin = 8,
    this.targetRepsMax = 12,
    this.restSeconds = 90,
  });

  final String exerciseId;
  final int targetSets;
  final int targetRepsMin;
  final int targetRepsMax;
  final int restSeconds;

  String get formattedReps => targetRepsMin == targetRepsMax
      ? '$targetRepsMin'
      : '$targetRepsMin–$targetRepsMax';

  PlannedExercise copyWith({
    String? exerciseId,
    int? targetSets,
    int? targetRepsMin,
    int? targetRepsMax,
    int? restSeconds,
  }) {
    return PlannedExercise(
      exerciseId: exerciseId ?? this.exerciseId,
      targetSets: targetSets ?? this.targetSets,
      targetRepsMin: targetRepsMin ?? this.targetRepsMin,
      targetRepsMax: targetRepsMax ?? this.targetRepsMax,
      restSeconds: restSeconds ?? this.restSeconds,
    );
  }

  Map<String, dynamic> toMap() => {
    'exerciseId': exerciseId,
    'targetSets': targetSets,
    'targetRepsMin': targetRepsMin,
    'targetRepsMax': targetRepsMax,
    'restSeconds': restSeconds,
  };

  factory PlannedExercise.fromMap(Map<dynamic, dynamic> map) {
    return PlannedExercise(
      exerciseId: map['exerciseId'] as String,
      targetSets: (map['targetSets'] as num?)?.toInt() ?? 3,
      targetRepsMin: (map['targetRepsMin'] as num?)?.toInt() ?? 8,
      targetRepsMax: (map['targetRepsMax'] as num?)?.toInt() ?? 12,
      restSeconds: (map['restSeconds'] as num?)?.toInt() ?? 90,
    );
  }
}

class WorkoutRoutine {
  const WorkoutRoutine({
    required this.id,
    required this.name,
    required this.exerciseIds,
    required this.weekdays,
    required this.preferredHour,
    required this.preferredMinute,
    required this.createdAt,
    this.isTemplate = false,
    this.completedCount = 0,
    this.dayLabel,
    this.isRestDay = false,
    this.plannedExercises = const [],
  });

  final String id;
  final String name;
  final List<String> exerciseIds;
  final List<int> weekdays; // DateTime.monday (1) .. DateTime.sunday (7)
  final int preferredHour;
  final int preferredMinute;
  final DateTime createdAt;
  final bool isTemplate;
  final int completedCount;
  final String? dayLabel;
  final bool isRestDay;
  final List<PlannedExercise> plannedExercises;

  List<PlannedExercise> get effectivePlannedExercises {
    if (plannedExercises.isNotEmpty) return plannedExercises;
    return exerciseIds.map((id) => PlannedExercise(exerciseId: id)).toList();
  }

  List<String> get effectiveExerciseIds {
    if (plannedExercises.isNotEmpty) {
      return plannedExercises.map((e) => e.exerciseId).toList();
    }
    return exerciseIds;
  }

  String get displayLabel =>
      (dayLabel != null && dayLabel!.trim().isNotEmpty) ? dayLabel! : name;

  /// Formats the next occurrence relative to [now] without storing stale text.
  String formatNextSchedule(DateTime now) {
    if (isRestDay) return 'Rest day';
    final time = DateFormat.jm().format(
      DateTime(now.year, now.month, now.day, preferredHour, preferredMinute),
    );
    if (weekdays.isEmpty) return time;
    if (weekdays.contains(now.weekday)) return 'Today, $time';
    final tomorrowWeekday = now.add(const Duration(days: 1)).weekday;
    if (weekdays.contains(tomorrowWeekday)) return 'Tomorrow, $time';
    const names = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };
    final dayLabelStr = weekdays.map((d) => names[d] ?? '').join('/');
    return '$dayLabelStr, $time';
  }

  WorkoutRoutine copyWith({
    String? name,
    List<String>? exerciseIds,
    List<int>? weekdays,
    int? preferredHour,
    int? preferredMinute,
    bool? isTemplate,
    int? completedCount,
    String? dayLabel,
    bool? isRestDay,
    List<PlannedExercise>? plannedExercises,
  }) {
    final nextPlanned = plannedExercises ?? this.plannedExercises;
    final nextIds =
        exerciseIds ??
        (plannedExercises != null
            ? plannedExercises.map((e) => e.exerciseId).toList()
            : this.exerciseIds);
    return WorkoutRoutine(
      id: id,
      name: name ?? this.name,
      exerciseIds: nextIds,
      weekdays: weekdays ?? this.weekdays,
      preferredHour: preferredHour ?? this.preferredHour,
      preferredMinute: preferredMinute ?? this.preferredMinute,
      createdAt: createdAt,
      isTemplate: isTemplate ?? this.isTemplate,
      completedCount: completedCount ?? this.completedCount,
      dayLabel: dayLabel ?? this.dayLabel,
      isRestDay: isRestDay ?? this.isRestDay,
      plannedExercises: nextPlanned,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'exerciseIds': effectiveExerciseIds,
    'weekdays': weekdays,
    'preferredHour': preferredHour,
    'preferredMinute': preferredMinute,
    'createdAt': createdAt.toIso8601String(),
    'isTemplate': isTemplate,
    'completedCount': completedCount,
    if (dayLabel != null) 'dayLabel': dayLabel,
    'isRestDay': isRestDay,
    'plannedExercises': effectivePlannedExercises
        .map((e) => e.toMap())
        .toList(),
  };

  factory WorkoutRoutine.fromMap(Map<dynamic, dynamic> map) {
    final rawIds = List<String>.from(map['exerciseIds'] as List? ?? const []);
    final rawPlanned = map['plannedExercises'] as List?;
    final migratedPlanned = rawPlanned != null && rawPlanned.isNotEmpty
        ? rawPlanned.whereType<Map>().map(PlannedExercise.fromMap).toList()
        : rawIds.map((id) => PlannedExercise(exerciseId: id)).toList();

    return WorkoutRoutine(
      id: map['id'] as String,
      name: map['name'] as String,
      exerciseIds: rawIds.isNotEmpty
          ? rawIds
          : migratedPlanned.map((e) => e.exerciseId).toList(),
      weekdays:
          (map['weekdays'] as List?)?.map((e) => (e as num).toInt()).toList() ??
          const [1, 3, 5],
      preferredHour: (map['preferredHour'] as num?)?.toInt() ?? 18,
      preferredMinute: (map['preferredMinute'] as num?)?.toInt() ?? 0,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String)
          : DateTime.now(),
      isTemplate: (map['isTemplate'] as bool?) ?? false,
      completedCount: (map['completedCount'] as num?)?.toInt() ?? 0,
      dayLabel: map['dayLabel'] as String?,
      isRestDay: (map['isRestDay'] as bool?) ?? false,
      plannedExercises: migratedPlanned,
    );
  }
}

class WorkoutSetLog {
  const WorkoutSetLog({
    required this.exerciseId,
    required this.setIndex,
    required this.reps,
    this.weightKg,
    required this.completed,
    this.completedAt,
    this.setType = SetType.working,
    this.rpe,
    this.actualRestSeconds,
    this.isTimed = false,
  });

  final String exerciseId;
  final int setIndex;
  final int reps;
  final double? weightKg;
  final bool completed;
  final DateTime? completedAt;
  final SetType setType;
  final int? rpe;
  final int? actualRestSeconds;
  final bool isTimed;

  double get effectiveWeightKg => weightKg ?? 0.0;

  WorkoutSetLog copyWith({
    int? setIndex,
    int? reps,
    double? weightKg,
    bool clearWeight = false,
    bool? completed,
    DateTime? completedAt,
    SetType? setType,
    int? rpe,
    bool clearRpe = false,
    int? actualRestSeconds,
    bool? isTimed,
  }) {
    return WorkoutSetLog(
      exerciseId: exerciseId,
      setIndex: setIndex ?? this.setIndex,
      reps: reps ?? this.reps,
      weightKg: clearWeight ? null : (weightKg ?? this.weightKg),
      completed: completed ?? this.completed,
      completedAt: completedAt ?? this.completedAt,
      setType: setType ?? this.setType,
      rpe: clearRpe ? null : (rpe ?? this.rpe),
      actualRestSeconds: actualRestSeconds ?? this.actualRestSeconds,
      isTimed: isTimed ?? this.isTimed,
    );
  }

  Map<String, dynamic> toMap() => {
    'exerciseId': exerciseId,
    'setIndex': setIndex,
    'reps': reps,
    if (weightKg != null) 'weightKg': weightKg,
    'completed': completed,
    if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
    'setType': setType.name,
    if (rpe != null) 'rpe': rpe,
    if (actualRestSeconds != null) 'actualRestSeconds': actualRestSeconds,
    'isTimed': isTimed,
  };

  factory WorkoutSetLog.fromMap(Map<dynamic, dynamic> map) {
    return WorkoutSetLog(
      exerciseId: map['exerciseId'] as String,
      setIndex: (map['setIndex'] as num).toInt(),
      reps: (map['reps'] as num).toInt(),
      weightKg: (map['weightKg'] as num?)?.toDouble(),
      completed: (map['completed'] as bool?) ?? false,
      completedAt: map['completedAt'] != null
          ? DateTime.parse(map['completedAt'] as String)
          : null,
      setType: SetType.values.firstWhere(
        (t) => t.name == map['setType'],
        orElse: () => SetType.working,
      ),
      rpe: (map['rpe'] as num?)?.toInt(),
      actualRestSeconds: (map['actualRestSeconds'] as num?)?.toInt(),
      isTimed: (map['isTimed'] as bool?) ?? false,
    );
  }
}

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.routineId,
    required this.routineName,
    required this.startedAt,
    required this.setLogs,
    this.finishedAt,
    this.elapsedSeconds = 0,
    this.estimatedCalories = 0,
    this.defaultRestSeconds = 90,
    this.restSeconds = 0,
    this.dayLabel,
    this.exerciseOrder = const [],
    this.exerciseIndex = 0,
    this.phase = 'workout',
    this.avgHeartRateBpm,
    this.maxHeartRateBpm,
    this.lastTickAt,
  });

  final String id;
  final String routineId;
  final String routineName;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final List<WorkoutSetLog> setLogs;
  final int elapsedSeconds;
  final int estimatedCalories;
  final int defaultRestSeconds;
  final int restSeconds;
  final String? dayLabel;

  /// Exercise order as shown in the player, so Resume can rebuild it.
  final List<String> exerciseOrder;

  /// Which exercise the person was on, and which part of the session
  /// ('warmup', 'workout' or 'cooldown'), so Resume continues from there.
  final int exerciseIndex;
  final String phase;

  /// From a Bluetooth heart rate monitor worn during the session. Null when
  /// none was connected (never estimated).
  final int? avgHeartRateBpm;
  final int? maxHeartRateBpm;

  /// When [elapsedSeconds] was last counted while the clock was running;
  /// null when paused or finished. Lets the clock keep going while the
  /// person is on another screen or out of the app.
  final DateTime? lastTickAt;

  /// Longest gap counted as workout time; a session left open overnight
  /// does not become a 9-hour workout.
  static const maxAwayGap = Duration(hours: 3);

  /// Elapsed seconds right now, including time since [lastTickAt].
  int liveElapsedSeconds(DateTime now) {
    final tick = lastTickAt;
    if (tick == null || finishedAt != null) return elapsedSeconds;
    final gap = now.difference(tick);
    if (gap.isNegative || gap > maxAwayGap) return elapsedSeconds;
    return elapsedSeconds + gap.inSeconds;
  }

  /// Adds the whole seconds since [lastTickAt] to [elapsedSeconds] and moves
  /// [lastTickAt] on by exactly those seconds, so the part of a second not
  /// yet counted carries over and the clock never drifts behind.
  WorkoutSession advanceClock(DateTime now) {
    final tick = lastTickAt;
    if (tick == null || finishedAt != null) return this;
    final gap = now.difference(tick);
    if (gap.isNegative || gap > maxAwayGap) return copyWith(lastTickAt: now);
    final secs = gap.inSeconds;
    if (secs == 0) return this;
    return copyWith(
      elapsedSeconds: elapsedSeconds + secs,
      lastTickAt: tick.add(Duration(seconds: secs)),
    );
  }

  bool get isInProgress => finishedAt == null;
  int get completedSets => setLogs.where((s) => s.completed).length;
  int get totalReps => setLogs
      .where((s) => s.completed && !s.isTimed)
      .fold(0, (sum, s) => sum + s.reps);
  int get activeSeconds =>
      elapsedSeconds > restSeconds ? elapsedSeconds - restSeconds : 0;
  double get totalVolumeKg => setLogs
      .where((s) => s.completed)
      .fold(0.0, (sum, s) => sum + (s.reps * s.effectiveWeightKg));

  WorkoutSession copyWith({
    DateTime? finishedAt,
    List<WorkoutSetLog>? setLogs,
    int? elapsedSeconds,
    int? estimatedCalories,
    int? defaultRestSeconds,
    int? restSeconds,
    String? dayLabel,
    DateTime? startedAt,
    List<String>? exerciseOrder,
    int? exerciseIndex,
    String? phase,
    int? avgHeartRateBpm,
    int? maxHeartRateBpm,
    Object? lastTickAt = _keep,
  }) {
    return WorkoutSession(
      id: id,
      routineId: routineId,
      routineName: routineName,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      setLogs: setLogs ?? this.setLogs,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      estimatedCalories: estimatedCalories ?? this.estimatedCalories,
      defaultRestSeconds: defaultRestSeconds ?? this.defaultRestSeconds,
      restSeconds: restSeconds ?? this.restSeconds,
      dayLabel: dayLabel ?? this.dayLabel,
      exerciseOrder: exerciseOrder ?? this.exerciseOrder,
      exerciseIndex: exerciseIndex ?? this.exerciseIndex,
      phase: phase ?? this.phase,
      avgHeartRateBpm: avgHeartRateBpm ?? this.avgHeartRateBpm,
      maxHeartRateBpm: maxHeartRateBpm ?? this.maxHeartRateBpm,
      lastTickAt: identical(lastTickAt, _keep)
          ? this.lastTickAt
          : lastTickAt as DateTime?,
    );
  }

  static const Object _keep = Object();

  Map<String, dynamic> toMap() => {
    'id': id,
    'routineId': routineId,
    'routineName': routineName,
    'startedAt': startedAt.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'setLogs': setLogs.map((s) => s.toMap()).toList(),
    'elapsedSeconds': elapsedSeconds,
    'estimatedCalories': estimatedCalories,
    'defaultRestSeconds': defaultRestSeconds,
    'restSeconds': restSeconds,
    if (dayLabel != null) 'dayLabel': dayLabel,
    'exerciseOrder': exerciseOrder,
    'exerciseIndex': exerciseIndex,
    'phase': phase,
    if (avgHeartRateBpm != null) 'avgHeartRateBpm': avgHeartRateBpm,
    if (maxHeartRateBpm != null) 'maxHeartRateBpm': maxHeartRateBpm,
    if (lastTickAt != null) 'lastTickAt': lastTickAt!.toIso8601String(),
  };

  factory WorkoutSession.fromMap(Map<dynamic, dynamic> map) {
    return WorkoutSession(
      id: map['id'] as String,
      routineId: map['routineId'] as String,
      routineName: map['routineName'] as String,
      startedAt: DateTime.parse(map['startedAt'] as String),
      finishedAt: map['finishedAt'] != null
          ? DateTime.parse(map['finishedAt'] as String)
          : null,
      setLogs: (map['setLogs'] as List? ?? const [])
          .whereType<Map>()
          .map(WorkoutSetLog.fromMap)
          .toList(),
      elapsedSeconds: (map['elapsedSeconds'] as num?)?.toInt() ?? 0,
      estimatedCalories: (map['estimatedCalories'] as num?)?.toInt() ?? 0,
      defaultRestSeconds: (map['defaultRestSeconds'] as num?)?.toInt() ?? 90,
      restSeconds: (map['restSeconds'] as num?)?.toInt() ?? 0,
      dayLabel: map['dayLabel'] as String?,
      exerciseOrder: List<String>.from(
        map['exerciseOrder'] as List? ?? const [],
      ),
      exerciseIndex: (map['exerciseIndex'] as num?)?.toInt() ?? 0,
      phase: (map['phase'] as String?) ?? 'workout',
      avgHeartRateBpm: (map['avgHeartRateBpm'] as num?)?.toInt(),
      maxHeartRateBpm: (map['maxHeartRateBpm'] as num?)?.toInt(),
      lastTickAt: map['lastTickAt'] is String
          ? DateTime.tryParse(map['lastTickAt'] as String)
          : null,
    );
  }
}

/// Sleep, heart rate and distance read from Health Connect / Apple Health
/// for one day. Every value is optional: null means Health had no data, and
/// the app shows nothing rather than a made-up number.
class HealthVitalsSnapshot {
  const HealthVitalsSnapshot({
    required this.dateKey,
    required this.updatedAt,
    this.avgHeartRateBpm,
    this.restingHeartRateBpm,
    this.sleepMinutes,
    this.healthDistanceKm,
    this.latestHeartRateBpm,
    this.latestHeartRateAt,
    this.minHeartRateBpm,
    this.maxHeartRateBpm,
    this.heartRateReadings,
    this.sources = const [],
    this.heartRateSeries = const [],
  });

  /// Today's heart rate, averaged per 5 minutes, for the graph.
  final List<(DateTime, int)> heartRateSeries;

  final String dateKey;
  final DateTime updatedAt;

  /// The newest heart rate reading today and when it was taken.
  final int? latestHeartRateBpm;
  final DateTime? latestHeartRateAt;
  final int? minHeartRateBpm;
  final int? maxHeartRateBpm;

  /// How many heart rate readings Health had today.
  final int? heartRateReadings;

  /// Apps that wrote the data (e.g. Noise, Samsung Health).
  final List<String> sources;
  final int? avgHeartRateBpm;
  final int? restingHeartRateBpm;

  /// Last night's sleep, counted on the day you woke up.
  final int? sleepMinutes;
  final double? healthDistanceKm;

  bool get hasHeartRate =>
      avgHeartRateBpm != null ||
      restingHeartRateBpm != null ||
      latestHeartRateBpm != null;
  bool get hasSleep => sleepMinutes != null;
  bool get hasAnyData => hasHeartRate || hasSleep || healthDistanceKm != null;

  Map<String, dynamic> toMap() => {
    'dateKey': dateKey,
    'updatedAt': updatedAt.toIso8601String(),
    if (avgHeartRateBpm != null) 'avgHeartRateBpm': avgHeartRateBpm,
    if (restingHeartRateBpm != null) 'restingHeartRateBpm': restingHeartRateBpm,
    if (sleepMinutes != null) 'sleepMinutes': sleepMinutes,
    if (healthDistanceKm != null) 'healthDistanceKm': healthDistanceKm,
    if (latestHeartRateBpm != null) 'latestHeartRateBpm': latestHeartRateBpm,
    if (latestHeartRateAt != null)
      'latestHeartRateAt': latestHeartRateAt!.toIso8601String(),
    if (minHeartRateBpm != null) 'minHeartRateBpm': minHeartRateBpm,
    if (maxHeartRateBpm != null) 'maxHeartRateBpm': maxHeartRateBpm,
    if (heartRateReadings != null) 'heartRateReadings': heartRateReadings,
    if (sources.isNotEmpty) 'sources': sources,
    if (heartRateSeries.isNotEmpty)
      'heartRateSeries': [
        for (final (t, b) in heartRateSeries) [t.toIso8601String(), b],
      ],
  };

  factory HealthVitalsSnapshot.fromMap(Map<dynamic, dynamic> map) {
    int? positiveInt(Object? v) {
      final n = (v as num?)?.round();
      return n != null && n > 0 ? n : null;
    }

    final km = (map['healthDistanceKm'] as num?)?.toDouble();
    return HealthVitalsSnapshot(
      dateKey: map['dateKey'] as String,
      updatedAt:
          DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      avgHeartRateBpm: positiveInt(map['avgHeartRateBpm']),
      restingHeartRateBpm: positiveInt(map['restingHeartRateBpm']),
      sleepMinutes: positiveInt(map['sleepMinutes']),
      healthDistanceKm: km != null && km > 0 ? km : null,
      latestHeartRateBpm: positiveInt(map['latestHeartRateBpm']),
      latestHeartRateAt: DateTime.tryParse(
        map['latestHeartRateAt'] as String? ?? '',
      ),
      minHeartRateBpm: positiveInt(map['minHeartRateBpm']),
      maxHeartRateBpm: positiveInt(map['maxHeartRateBpm']),
      heartRateReadings: positiveInt(map['heartRateReadings']),
      sources: List<String>.from(map['sources'] as List? ?? const []),
      heartRateSeries: [
        for (final p in (map['heartRateSeries'] as List? ?? const []))
          if (p is List &&
              p.length == 2 &&
              DateTime.tryParse('${p[0]}') != null &&
              p[1] is num)
            (DateTime.parse('${p[0]}'), (p[1] as num).round()),
      ],
    );
  }
}

/// One food inside a saved diet meal, with its nutrition already worked out
/// for the chosen servings and oil, so logging it later needs no lookup.
class DietMealItem {
  const DietMealItem({
    required this.foodId,
    required this.foodName,
    required this.servingLabel,
    required this.servings,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.oilLevel,
    this.proteinQuality = ProteinQuality.incomplete,
  });

  final String foodId;
  final String foodName;
  final String servingLabel;
  final double servings;
  final OilLevel? oilLevel;
  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final ProteinQuality proteinQuality;

  Map<String, dynamic> toMap() => {
    'foodId': foodId,
    'foodName': foodName,
    'servingLabel': servingLabel,
    'servings': servings,
    if (oilLevel != null) 'oilLevel': oilLevel!.name,
    'calories': calories,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
    'proteinQuality': proteinQuality.name,
  };

  factory DietMealItem.fromMap(Map<dynamic, dynamic> map) {
    double n(String k) => (map[k] as num?)?.toDouble() ?? 0;
    final oil = map['oilLevel'] as String?;
    return DietMealItem(
      foodId: map['foodId'] as String,
      foodName: (map['foodName'] as String?) ?? 'Food',
      servingLabel: (map['servingLabel'] as String?) ?? '1 serving',
      servings: (map['servings'] as num?)?.toDouble() ?? 1,
      oilLevel: oil == null
          ? null
          : OilLevel.values.firstWhere(
              (o) => o.name == oil,
              orElse: () => OilLevel.normal,
            ),
      calories: n('calories'),
      proteinG: n('proteinG'),
      carbsG: n('carbsG'),
      fatG: n('fatG'),
      proteinQuality: ProteinQuality.values.firstWhere(
        (q) => q.name == map['proteinQuality'],
        orElse: () => ProteinQuality.incomplete,
      ),
    );
  }
}

/// A meal the person built once and can log again in one tap, any day.
class SavedMealPlan {
  const SavedMealPlan({
    required this.id,
    required this.name,
    required this.mealSlot,
    required this.items,
    required this.createdAt,
  });

  final String id;
  final String name;
  final MealSlot mealSlot;
  final List<DietMealItem> items;
  final DateTime createdAt;

  double get calories => items.fold(0, (s, i) => s + i.calories);
  double get proteinG => items.fold(0, (s, i) => s + i.proteinG);
  double get carbsG => items.fold(0, (s, i) => s + i.carbsG);
  double get fatG => items.fold(0, (s, i) => s + i.fatG);

  SavedMealPlan copyWith({
    String? name,
    MealSlot? mealSlot,
    List<DietMealItem>? items,
  }) => SavedMealPlan(
    id: id,
    name: name ?? this.name,
    mealSlot: mealSlot ?? this.mealSlot,
    items: items ?? this.items,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'mealSlot': mealSlot.name,
    'items': items.map((i) => i.toMap()).toList(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory SavedMealPlan.fromMap(Map<dynamic, dynamic> map) => SavedMealPlan(
    id: map['id'] as String,
    name: (map['name'] as String?) ?? 'My meal',
    mealSlot: MealSlot.values.firstWhere(
      (m) => m.name == map['mealSlot'],
      orElse: () => MealSlot.lunch,
    ),
    items: (map['items'] as List? ?? const [])
        .whereType<Map>()
        .map(DietMealItem.fromMap)
        .toList(),
    createdAt:
        DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
  );
}
