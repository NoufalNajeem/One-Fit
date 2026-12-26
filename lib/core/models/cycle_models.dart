import 'package:flutter/foundation.dart';

/// Bleeding logged for a day. Spotting never starts a new cycle; light,
/// medium or heavy flow on a new day does (Day 1).
enum FlowLevel {
  none('None'),
  spotting('Spotting'),
  light('Light'),
  medium('Medium'),
  heavy('Heavy');

  const FlowLevel(this.label);
  final String label;

  /// A real period day (not none, not spotting).
  bool get isPeriod => index >= FlowLevel.light.index;
}

enum CycleSymptom {
  cramps('Cramps'),
  bloating('Bloating'),
  headache('Headache'),
  fatigue('Fatigue'),
  backache('Backache'),
  tender('Tender breasts'),
  nausea('Nausea');

  const CycleSymptom(this.label);
  final String label;
}

enum CycleMood {
  happy('Happy'),
  calm('Calm'),
  low('Low'),
  irritable('Irritable'),
  anxious('Anxious');

  const CycleMood(this.label);
  final String label;
}

enum CycleEnergy {
  low('Low energy'),
  okay('Okay'),
  high('High energy');

  const CycleEnergy(this.label);
  final String label;
}

enum CyclePhase {
  menstrual('Menstrual'),
  follicular('Follicular'),
  ovulatory('Ovulatory'),
  luteal('Luteal');

  const CyclePhase(this.label);
  final String label;
}

/// The person's cycle settings.
@immutable
class CycleSettings {
  const CycleSettings({
    this.enabled = false,
    this.cycleLength = defaultCycle,
    this.periodLength = defaultPeriod,
    this.irregular = false,
    this.notifyBefore = true,
    this.notifyExpected = true,
    this.discreet = true,
    this.promptDismissed = false,
    this.notYetDate,
    this.daysBefore = defaultDaysBefore,
    this.discreetText = '',
  });

  static const minCycle = 21;
  static const maxCycle = 40;
  static const defaultCycle = 28;
  static const minPeriod = 2;
  static const maxPeriod = 8;
  static const defaultPeriod = 5;
  static const minDaysBefore = 1;
  static const maxDaysBefore = 7;
  static const defaultDaysBefore = 3;
  static const defaultDiscreetText = 'Fit One check-in';
  static const maxDiscreetLength = 40;

  final bool enabled;
  final int cycleLength;
  final int periodLength;

  /// Irregular cycles (PCOS or varying lengths): predictions use the
  /// average of recent cycles and show a window, not a single day.
  final bool irregular;

  /// Notify [daysBefore] days before the expected period.
  final bool notifyBefore;

  /// How many days before the expected period the heads-up comes (1 to 7).
  final int daysBefore;

  /// The person's own lock-screen text in discreet mode; empty uses
  /// [defaultDiscreetText].
  final String discreetText;

  /// What a discreet notification says.
  String get discreetTitle {
    final own = discreetText.trim();
    return own.isEmpty ? defaultDiscreetText : own;
  }

  /// Notify on the expected day.
  final bool notifyExpected;

  /// Lock-screen text says only "Fit One check-in".
  final bool discreet;

  /// "Not now" was tapped on the gentle setup prompt.
  final bool promptDismissed;

  /// "Not yet" was tapped on "Has your period started?" that day.
  final String? notYetDate;

  CycleSettings copyWith({
    bool? enabled,
    int? cycleLength,
    int? periodLength,
    bool? irregular,
    bool? notifyBefore,
    bool? notifyExpected,
    bool? discreet,
    bool? promptDismissed,
    String? notYetDate,
    int? daysBefore,
    String? discreetText,
  }) => CycleSettings(
    enabled: enabled ?? this.enabled,
    cycleLength: (cycleLength ?? this.cycleLength).clamp(minCycle, maxCycle),
    periodLength: (periodLength ?? this.periodLength).clamp(
      minPeriod,
      maxPeriod,
    ),
    irregular: irregular ?? this.irregular,
    notifyBefore: notifyBefore ?? this.notifyBefore,
    notifyExpected: notifyExpected ?? this.notifyExpected,
    discreet: discreet ?? this.discreet,
    promptDismissed: promptDismissed ?? this.promptDismissed,
    notYetDate: notYetDate ?? this.notYetDate,
    daysBefore: (daysBefore ?? this.daysBefore).clamp(
      minDaysBefore,
      maxDaysBefore,
    ),
    discreetText: _trimText(discreetText ?? this.discreetText),
  );

  static String _trimText(String s) {
    final t = s.trim();
    return t.length > maxDiscreetLength ? t.substring(0, maxDiscreetLength) : t;
  }

  Map<String, dynamic> toMap() => {
    'enabled': enabled,
    'cycleLength': cycleLength,
    'periodLength': periodLength,
    'irregular': irregular,
    'notifyBefore': notifyBefore,
    'notifyExpected': notifyExpected,
    'discreet': discreet,
    'promptDismissed': promptDismissed,
    'notYetDate': notYetDate,
    'daysBefore': daysBefore,
    'discreetText': discreetText,
  };

  factory CycleSettings.fromMap(Map<dynamic, dynamic> m) => CycleSettings(
    enabled: m['enabled'] as bool? ?? false,
    cycleLength: ((m['cycleLength'] as num?)?.toInt() ?? defaultCycle).clamp(
      minCycle,
      maxCycle,
    ),
    periodLength: ((m['periodLength'] as num?)?.toInt() ?? defaultPeriod).clamp(
      minPeriod,
      maxPeriod,
    ),
    irregular: m['irregular'] as bool? ?? false,
    notifyBefore: m['notifyBefore'] as bool? ?? true,
    notifyExpected: m['notifyExpected'] as bool? ?? true,
    discreet: m['discreet'] as bool? ?? true,
    promptDismissed: m['promptDismissed'] as bool? ?? false,
    notYetDate: m['notYetDate'] as String?,
    daysBefore: ((m['daysBefore'] as num?)?.toInt() ?? defaultDaysBefore).clamp(
      minDaysBefore,
      maxDaysBefore,
    ),
    discreetText: _trimText(m['discreetText'] as String? ?? ''),
  );
}

/// One period: its first day and, once known, its last day (inclusive).
@immutable
class CyclePeriodRange {
  const CyclePeriodRange({required this.start, this.end});

  final DateTime start;

  /// Null while the period is still going (or the end was not logged).
  final DateTime? end;

  CyclePeriodRange copyWith({
    DateTime? start,
    DateTime? end,
    bool clearEnd = false,
  }) => CyclePeriodRange(
    start: start ?? this.start,
    end: clearEnd ? null : (end ?? this.end),
  );

  Map<String, dynamic> toMap() => {
    'start': start.toIso8601String(),
    'end': end?.toIso8601String(),
  };

  factory CyclePeriodRange.fromMap(Map<dynamic, dynamic> m) => CyclePeriodRange(
    start: DateTime.parse(m['start'] as String),
    end: m['end'] == null ? null : DateTime.parse(m['end'] as String),
  );

  @override
  bool operator ==(Object other) =>
      other is CyclePeriodRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// What was logged for one day.
@immutable
class CycleDailyLog {
  const CycleDailyLog({
    required this.dateKey,
    this.flow = FlowLevel.none,
    this.symptoms = const {},
    this.mood,
    this.energy,
    this.note = '',
  });

  final String dateKey;
  final FlowLevel flow;
  final Set<CycleSymptom> symptoms;
  final CycleMood? mood;
  final CycleEnergy? energy;
  final String note;

  bool get isEmpty =>
      flow == FlowLevel.none &&
      symptoms.isEmpty &&
      mood == null &&
      energy == null &&
      note.trim().isEmpty;

  Map<String, dynamic> toMap() => {
    'dateKey': dateKey,
    'flow': flow.name,
    'symptoms': [for (final s in symptoms) s.name],
    'mood': mood?.name,
    'energy': energy?.name,
    'note': note,
  };

  factory CycleDailyLog.fromMap(Map<dynamic, dynamic> m) {
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    return CycleDailyLog(
      dateKey: m['dateKey'] as String,
      flow: byName(FlowLevel.values, m['flow']) ?? FlowLevel.none,
      symptoms: {
        for (final s in (m['symptoms'] as List? ?? const []))
          ?byName(CycleSymptom.values, s),
      },
      mood: byName(CycleMood.values, m['mood']),
      energy: byName(CycleEnergy.values, m['energy']),
      note: m['note'] as String? ?? '',
    );
  }
}

/// A food that may ease period discomfort. [foodId] points to Fit One's
/// food list when it has the food; otherwise the numbers here are used.
@immutable
class ReliefFoodItem {
  const ReliefFoodItem({
    required this.id,
    required this.name,
    required this.serving,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.nutrients,
    required this.why,
    this.foodId,
    this.kerala = false,
  });

  final String id;
  final String name;
  final String? foodId;
  final String serving;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final List<String> nutrients;
  final String why;
  final bool kerala;

  factory ReliefFoodItem.fromMap(Map<dynamic, dynamic> m) => ReliefFoodItem(
    id: m['id'] as String,
    name: m['name'] as String,
    foodId: m['foodId'] as String?,
    serving: m['serving'] as String,
    kcal: (m['kcal'] as num).toDouble(),
    proteinG: (m['proteinG'] as num).toDouble(),
    carbsG: (m['carbsG'] as num).toDouble(),
    fatG: (m['fatG'] as num).toDouble(),
    nutrients: [for (final n in m['nutrients'] as List) n as String],
    why: m['why'] as String,
    kerala: m['kerala'] as bool? ?? false,
  );
}

/// A gentle move for period discomfort, with breathing and a pose
/// animation ([poseId] names the pose frames to draw).
@immutable
class ReliefExercise {
  const ReliefExercise({
    required this.id,
    required this.name,
    required this.target,
    required this.seconds,
    required this.inhaleSeconds,
    required this.exhaleSeconds,
    required this.steps,
    required this.comfortNote,
    required this.poseId,
  });

  final String id;
  final String name;
  final String target;
  final int seconds;
  final int inhaleSeconds;
  final int exhaleSeconds;
  final List<String> steps;
  final String comfortNote;
  final String poseId;

  String get breathing => 'Inhale ${inhaleSeconds}s, exhale ${exhaleSeconds}s';

  factory ReliefExercise.fromMap(Map<dynamic, dynamic> m) => ReliefExercise(
    id: m['id'] as String,
    name: m['name'] as String,
    target: m['target'] as String,
    seconds: (m['seconds'] as num).toInt(),
    inhaleSeconds: (m['inhaleSeconds'] as num).toInt(),
    exhaleSeconds: (m['exhaleSeconds'] as num).toInt(),
    steps: [for (final s in m['steps'] as List) s as String],
    comfortNote: m['comfortNote'] as String,
    poseId: m['poseId'] as String,
  );
}

/// What a phase usually feels like and how to adapt training and food.
@immutable
class CyclePhaseGuide {
  const CyclePhaseGuide({
    required this.phase,
    required this.summary,
    required this.training,
    required this.nutrition,
  });

  final CyclePhase phase;
  final String summary;
  final String training;
  final String nutrition;

  factory CyclePhaseGuide.fromMap(Map<dynamic, dynamic> m) => CyclePhaseGuide(
    phase: CyclePhase.values.firstWhere((p) => p.name == m['phase']),
    summary: m['summary'] as String,
    training: m['training'] as String,
    nutrition: m['nutrition'] as String,
  );
}

@immutable
class ReliefTip {
  const ReliefTip({required this.title, required this.text});

  final String title;
  final String text;

  factory ReliefTip.fromMap(Map<dynamic, dynamic> m) =>
      ReliefTip(title: m['title'] as String, text: m['text'] as String);
}

/// Everything in assets/data/cycle_relief.json.
@immutable
class CycleRelief {
  const CycleRelief({
    required this.phases,
    required this.foods,
    required this.exercises,
    required this.tips,
    required this.seeDoctor,
    required this.sources,
  });

  final List<CyclePhaseGuide> phases;
  final List<ReliefFoodItem> foods;
  final List<ReliefExercise> exercises;
  final List<ReliefTip> tips;

  /// When to see a doctor, shown with the disclaimer.
  final List<String> seeDoctor;
  final List<String> sources;

  CyclePhaseGuide guideFor(CyclePhase p) =>
      phases.firstWhere((g) => g.phase == p);

  factory CycleRelief.fromMap(Map<dynamic, dynamic> m) => CycleRelief(
    phases: [
      for (final p in m['phases'] as List) CyclePhaseGuide.fromMap(p as Map),
    ],
    foods: [
      for (final f in m['foods'] as List) ReliefFoodItem.fromMap(f as Map),
    ],
    exercises: [
      for (final e in m['exercises'] as List) ReliefExercise.fromMap(e as Map),
    ],
    tips: [for (final t in m['tips'] as List) ReliefTip.fromMap(t as Map)],
    seeDoctor: [for (final s in m['seeDoctor'] as List) s as String],
    sources: [for (final s in m['sources'] as List) s as String],
  );
}
