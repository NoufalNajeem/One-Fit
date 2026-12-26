import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/burn_providers.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/models/diet_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/diet_providers.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/coach_engine.dart';
import '../../core/utils/coach_hello.dart';
import '../../core/utils/coach_skills.dart';
import '../../core/utils/coach_places.dart';
import '../../core/utils/diet_compatibility.dart';
import '../../core/utils/energy_balance.dart';
import '../../core/utils/everyday_protein.dart';
import '../../core/utils/summary_advice.dart';
import '../../core/widgets/robot_icon.dart';
import '../learn/learn_screen.dart';
import '../profile/profile_screen.dart';
import '../shell/app_shell.dart';
import '../today/daily_summary.dart';
import '../tour/app_tour.dart';
import '../cycle/cycle_screen.dart';
import '../cycle/relief_hub_screen.dart';
import '../nutrition/log_food_sheet.dart';

import '../progress/summary_advice_card.dart';

/// Today's data (and the food and exercise lists, workouts, the week and
/// body numbers) gathered for the assistant.
final coachDataProvider = Provider<CoachData>((ref) {
  final profile = ref.watch(userProfileProvider);
  final plan = ref.watch(nutritionPlanProvider);
  final totals = ref.watch(todayNutritionTotalsProvider);
  final logs = ref.watch(foodLogProvider);
  final activity = ref.watch(activityProvider);
  final vitals = ref.watch(todayVitalsProvider);
  final sessions = ref.watch(workoutSessionsProvider);
  final weights = ref.watch(weightEntriesProvider);
  final burned = ref.watch(todayBurnedCaloriesProvider);
  final foods = ref.watch(allFoodsProvider).value ?? const <FoodItem>[];
  final exercises =
      ref.watch(bundledExercisesProvider).value ?? const <Exercise>[];
  final todayPlan = ref.watch(todayDayPlanProvider);
  final days = ref.watch(lastSevenDaysProvider);
  final cycle = ref.watch(cycleProvider);
  final now = clock.now();
  final today = FitStorage.dateKey(now);
  final weekStart = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final done =
      sessions.where((s) => !s.isInProgress && s.completedSets > 0).toList()
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  final todayDone = done
      .where((s) => FitStorage.dateKey(s.startedAt) == today)
      .toList();

  final kcalLeft = plan.targetCalories - totals.calories;
  final preferKerala = profile.cuisinePreference == CuisinePreference.kerala;
  double score(FoodItem f) =>
      f.proteinG / f.calories +
      (preferKerala && f.cuisine == 'kerala' ? 0.02 : 0.0);
  // Everyday protein (eggs, chicken, soya, paneer, curd, whey, beef,
  // fish...) first, picked for the goal and the diet; then the rest.
  final dietPrefs = ref.watch(dietPlanProvider)?.preferences;
  // Profile > Settings > Food type first; else the diet plan's choice.
  final eats = profile.foodPattern ?? dietPrefs?.pattern ?? DietPattern.nonveg;
  final everyday = EverydayProteins.pick(
    foods: foods,
    goal: profile.goalType,
    kcalLeft: kcalLeft,
    pattern: eats,
    avoid: dietPrefs?.avoid ?? const {},
    count: 8,
  );
  final others =
      foods
          .where(
            (f) =>
                f.proteinG >= 8 &&
                f.calories > 0 &&
                f.calories <= kcalLeft &&
                f.category != 'Fats & Oils' &&
                eats.allows(DietCompatibility.inferPattern(f)) &&
                !everyday.contains(f),
          )
          .toList()
        ..sort((a, b) => score(b).compareTo(score(a)));
  final suggestions = [...everyday, ...others];

  final week = days.isEmpty ? null : WeekTotals.from(days);
  final yesterday = days.length > 1 ? days[1] : null;
  final paceKcal = profile.goalPace.kcalFor(profile.goalType);
  final pace = profile.goalType.losing
      ? -paceKcal * 7 / 7700
      : profile.goalType.gaining
      ? paceKcal * 7 / 7700
      : 0.0;

  // The calorie balance, as on the Daily summary: today so far, this week
  // and this month.
  final foodByDay = <String, List<FoodLogEntry>>{};
  for (final f in FitStorage.loadAllFoodLogs()) {
    (foodByDay[FitStorage.dateKey(f.loggedAt)] ??= []).add(f);
  }
  EnergyDay energyOn(DateTime day) {
    final key = FitStorage.dateKey(day);
    final isToday = key == today;
    return EnergyBalance.day(
      day: day,
      profile: profile,
      steps: isToday
          ? activity.todaySteps
          : (FitStorage.loadStepSnapshot(key)?.steps ?? 0),
      foods: foodByDay[key] ?? const [],
      sessions: sessions,
      weights: weights,
      now: isToday ? now : null,
    );
  }

  EnergyPeriod periodOf((DateTime, DateTime) range) => EnergyPeriod(
    start: range.$1,
    end: range.$2,
    days: [
      for (final d in EnergyBalance.daysBetween(range.$1, range.$2, now))
        energyOn(d),
    ],
  );

  return CoachData(
    energyToday: energyOn(now),
    energyWeek: periodOf(EnergyBalance.weekOf(now)),
    energyMonth: periodOf(EnergyBalance.monthOf(now)),
    plannedDaily: EnergyBalance.plannedDaily(profile),
    name: profile.name.trim().split(RegExp(r'\s+')).first,
    now: now,
    goal: profile.goalType,
    foodPattern: eats,
    kcalTarget: plan.targetCalories,
    proteinTarget: plan.proteinGrams,
    carbsTarget: plan.carbsGrams,
    fatTarget: plan.fatGrams,
    kcalEaten: totals.calories,
    proteinEaten: totals.proteinG,
    carbsEaten: totals.carbsG,
    fatEaten: totals.fatG,
    foodLogs: logs,
    waterMl: ref.watch(todayWaterMlProvider),
    waterGoalMl: plan.waterGoalMl,
    steps: activity.todaySteps,
    stepGoal: profile.dailyStepGoal,
    stepSource: activity.stepSource == 'Phone' ? 'phone' : activity.stepSource,
    activeMinutes: activity.activeMinutes,
    burnedKcal: burned.total,
    latestHeartRate: vitals?.latestHeartRateBpm ?? vitals?.avgHeartRateBpm,
    latestHeartRateAt: vitals?.latestHeartRateAt,
    maxHeartRate: vitals?.maxHeartRateBpm,
    minHeartRate: vitals?.minHeartRateBpm,
    restingHeartRate: vitals?.restingHeartRateBpm,
    sleepMinutes: vitals?.sleepMinutes,
    workoutsToday: todayDone.length,
    workoutsThisWeek: done
        .where((s) => !s.startedAt.isBefore(weekStart))
        .length,
    lastWorkoutName: todayDone.isEmpty
        ? null
        : (todayDone.last.dayLabel ?? todayDone.last.routineName),
    weightKg: weights.isEmpty ? profile.weightKg : weights.last.weightKg,
    goalWeightKg: profile.goalWeightKg,
    suggestions: suggestions.take(5).toList(),
    foods: foods,
    exercises: exercises,
    sessions: done,
    todayPlanName: todayPlan == null || todayPlan.isRestDay
        ? null
        : todayPlan.displayLabel,
    todayPlanCount: todayPlan?.effectiveExerciseIds.length ?? 0,
    week: week,
    todayAdvice: days.isEmpty
        ? const []
        : SummaryAdvice.forDay(
            days.first,
            plan,
            stepGoal: profile.dailyStepGoal,
            dayOver: false,
          ),
    weekAdvice: week == null
        ? const []
        : SummaryAdvice.forWeek(week, plan, stepGoal: profile.dailyStepGoal),
    heightCm: profile.heightCm,
    ageYears: profile.age,
    bmr: plan.bmr,
    tdee: plan.tdee,
    paceKgPerWeek: pace,
    yesterdayKcal: yesterday?.caloriesEaten,
    yesterdayProtein: yesterday?.proteinG,
    yesterdaySteps: yesterday?.steps,
    yesterdayWaterMl: yesterday?.waterMl,
    recentLogs: {
      today: logs,
      for (var i = 1; i < 7; i++)
        FitStorage.dateKey(
          DateTime(now.year, now.month, now.day - i),
        ): FitStorage.loadFoodLogsForDateKey(
          FitStorage.dateKey(DateTime(now.year, now.month, now.day - i)),
        ),
    },
    weights: weights,
    heartRateSeries: vitals?.heartRateSeries ?? const [],
    female: profile.sex == BiologicalSex.female,
    cycleSettings: cycle.settings,
    cycle: ref.watch(cycleStatusProvider),
    cyclePeriods: cycle.periods,
    cycleToday: cycle.logs[today],
    cycleRelief: ref.watch(cycleReliefProvider).value,
  );
});

/// Kai's lines for now, from today's numbers.
List<CoachTip> kaiTips(
  WidgetRef ref,
  DateTime now, {
  CoachPage page = CoachPage.today,
}) {
  final profile = ref.read(userProfileProvider);
  final plan = ref.read(nutritionPlanProvider);
  final totals = ref.read(todayNutritionTotalsProvider);
  final activity = ref.read(activityProvider);
  final todayPlan = ref.read(todayDayPlanProvider);
  final sessions = ref.read(workoutSessionsProvider);
  final today = FitStorage.dateKey(now);
  return CoachHello.tips(
    name: profile.name,
    hour: now.hour,
    kcalLeft: plan.targetCalories - totals.calories,
    proteinLeft: plan.proteinGrams - totals.proteinG,
    anyFoodLogged: ref.read(foodLogProvider).isNotEmpty,
    waterMl: ref.read(todayWaterMlProvider),
    waterGoalMl: plan.waterGoalMl,
    steps: activity.todaySteps,
    stepGoal: profile.dailyStepGoal,
    sleepMinutes: ref.read(todayVitalsProvider)?.sleepMinutes,
    todayPlan: todayPlan == null || todayPlan.isRestDay
        ? null
        : todayPlan.displayLabel,
    workoutsToday: sessions
        .where(
          (s) =>
              !s.isInProgress &&
              s.completedSets > 0 &&
              FitStorage.dateKey(s.startedAt) == today,
        )
        .length,
    day: now.difference(DateTime(now.year)).inDays,
    female: profile.sex == BiologicalSex.female,
    cycleSettings: ref.read(cycleProvider).settings,
    cycle: ref.read(cycleStatusProvider),
    today: now,
    page: page,
  );
}

/// Whether Kai talks by itself. Off in widget tests, so its timers and
/// text never surprise a test; a test can switch it on.
bool kaiAutoTalk = kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

/// The robot button that opens the chat with Kai. On pages with a title
/// bar, Kai says something about that page in a bubble just left of the
/// robot (where Today's line sits), soon after the page opens and again
/// now and then while it stays open; tapping the bubble asks that question
/// in the chat. Today uses [KaiTicker] instead ([hello] false).
class CoachButton extends ConsumerStatefulWidget {
  const CoachButton({
    super.key,
    this.hello = true,
    this.page = CoachPage.today,
  });

  final bool hello;

  /// Which page the button is on: picks the bubble's lines.
  final CoachPage page;

  /// Kept for older tests: same switch as [kaiAutoTalk].
  static bool get autoHello => kaiAutoTalk;
  static set autoHello(bool on) => kaiAutoTalk = on;

  /// The same page speaks again on opening only after this long.
  static const helloGap = Duration(seconds: 30);

  /// While a page stays open, Kai speaks again this often.
  static const repeatEvery = Duration(seconds: 40);

  /// How long a bubble stays.
  static const showFor = Duration(milliseconds: 5500);

  static final Map<CoachPage, DateTime> _lastHello = {};
  static final Map<CoachPage, int> _turn = {};

  @visibleForTesting
  static void resetHello() {
    _lastHello.clear();
    _turn.clear();
  }

  /// The line for [turn] from [tips]: the first one first, then round the
  /// rest. Pure, so tested.
  static CoachTip pick(List<CoachTip> tips, int turn) {
    if (tips.isEmpty) return const CoachTip('');
    if (turn == 0 || tips.length == 1) return tips.first;
    return tips[1 + (turn - 1) % (tips.length - 1)];
  }

  @override
  ConsumerState<CoachButton> createState() => _CoachButtonState();
}

class _CoachButtonState extends ConsumerState<CoachButton>
    with WidgetsBindingObserver {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _bubble = GlobalKey<_HelloBubbleState>();
  Timer? _showTimer;
  Timer? _hideTimer;
  Timer? _repeat;
  CoachTip _tip = const CoachTip('');

  @override
  void initState() {
    super.initState();
    if (widget.hello && kaiAutoTalk) {
      WidgetsBinding.instance.addObserver(this);
      _showTimer = Timer(const Duration(milliseconds: 900), () {
        final last = CoachButton._lastHello[widget.page];
        if (last == null ||
            clock.now().difference(last) >= CoachButton.helloGap) {
          _hello();
        }
      });
      _repeat = Timer.periodic(CoachButton.repeatEvery, (_) => _hello());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _goodbye();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _showTimer?.cancel();
    _hideTimer?.cancel();
    _repeat?.cancel();
    super.dispose();
  }

  void _hello() {
    if (!mounted || _portal.isShowing) return;
    // Only the page in front talks (not one under a sheet or a route).
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final now = clock.now();
    final tips = kaiTips(ref, now, page: widget.page);
    final turn = CoachButton._turn[widget.page] ?? 0;
    CoachButton._turn[widget.page] = turn + 1;
    _tip = CoachButton.pick(tips, turn);
    if (_tip.text.isEmpty) return;
    CoachButton._lastHello[widget.page] = now;
    setState(() {});
    _portal.show();
    _hideTimer?.cancel();
    _hideTimer = Timer(CoachButton.showFor, _goodbye);
  }

  Future<void> _goodbye() async {
    _hideTimer?.cancel();
    await _bubble.currentState?.leave();
    if (mounted && _portal.isShowing) _portal.hide();
  }

  void _open([String? ask]) {
    _goodbye();
    showCoachSheet(context, ask: ask);
  }

  @override
  Widget build(BuildContext context) {
    // Room to the left of the robot, minus the screen edge.
    final room = MediaQuery.sizeOf(context).width - 48 - Gap.lg * 2;
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) => Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.centerLeft,
            followerAnchor: Alignment.centerRight,
            offset: const Offset(-Gap.xxs, 0),
            child: _HelloBubble(
              key: _bubble,
              text: _tip.text,
              maxWidth: math.min(280, room),
              onTap: () => _open(_tip.ask),
            ),
          ),
        ),
        child: IconButton.filledTonal(
          tooltip: 'Ask Kai',
          onPressed: _open,
          icon: AnimatedRobotIcon(size: 26, color: context.fit.accentText),
        ),
      ),
    );
  }
}

/// Today's line beside the robot: Kai keeps talking, a new line every few
/// seconds (a greeting with its name, then water, food, protein, steps,
/// the day's workout, the daily summary and tips). Tap a line to ask it.
/// Pauses while the app is in the background.
class KaiTicker extends ConsumerStatefulWidget {
  const KaiTicker({super.key});

  static const every = Duration(seconds: 6);

  @override
  ConsumerState<KaiTicker> createState() => _KaiTickerState();
}

class _KaiTickerState extends ConsumerState<KaiTicker>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (!kaiAutoTalk) return;
    _timer = Timer.periodic(KaiTicker.every, (_) {
      if (mounted) setState(() => _index++);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kaiAutoTalk) return const SizedBox(height: 48);
    // Rebuild when the day's numbers change.
    ref.watch(todayNutritionTotalsProvider);
    ref.watch(todayWaterMlProvider);
    final tips = kaiTips(ref, clock.now());
    // The greeting once, then round the rest.
    final tip = _index == 0
        ? tips.first
        : tips[1 + (_index - 1) % (tips.length - 1)];
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.centerRight,
        child: AnimatedSwitcher(
          duration: reduce ? Duration.zero : Motion.medium,
          switchInCurve: Motion.emphasizedDecelerate,
          switchOutCurve: Motion.emphasizedAccelerate,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0.08, 0),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: _TipBubble(
            key: ValueKey(_index),
            text: tip.text,
            onTap: () => showCoachSheet(context, ask: tip.ask),
          ),
        ),
      ),
    );
  }
}

/// Kai's line with a tail pointing right, at the robot.
class _TipBubble extends StatelessWidget {
  const _TipBubble({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final light = Theme.of(context).brightness == Brightness.light;
    final fill = light ? colors.surface : colors.surfaceContainerHigh;
    return Semantics(
      button: true,
      label: '$text. Tap to ask Kai',
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.sm,
                  vertical: Gap.xs,
                ),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(Radii.input),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            CustomPaint(
              size: const Size(7, 12),
              painter: _TailPainter(fill, colors.outlineVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// A speech bubble with its tail pointing right, at the robot. It grows out
/// of the tail when it appears and shrinks back when it leaves.
class _HelloBubble extends StatefulWidget {
  const _HelloBubble({
    super.key,
    required this.text,
    required this.onTap,
    this.maxWidth = 280,
  });

  final String text;
  final VoidCallback onTap;
  final double maxWidth;

  @override
  State<_HelloBubble> createState() => _HelloBubbleState();
}

class _HelloBubbleState extends State<_HelloBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.medium,
    reverseDuration: Motion.short,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  Future<void> leave() async {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    await _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final light = Theme.of(context).brightness == Brightness.light;
    final fill = light ? colors.surface : colors.surfaceContainerHigh;
    final grow = CurvedAnimation(
      parent: _c,
      curve: Motion.emphasizedDecelerate,
      reverseCurve: Motion.emphasizedAccelerate,
    );
    return FadeTransition(
      opacity: grow,
      child: ScaleTransition(
        scale: Tween(begin: 0.6, end: 1.0).animate(grow),
        alignment: Alignment.centerRight,
        child: Semantics(
          button: true,
          label: '${widget.text}. Tap to ask Kai',
          child: GestureDetector(
            onTap: widget.onTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  constraints: BoxConstraints(maxWidth: widget.maxWidth),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.sm,
                    vertical: Gap.xs,
                  ),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(Radii.input),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    widget.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                CustomPaint(
                  size: const Size(7, 12),
                  painter: _TailPainter(fill, colors.outlineVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter(this.fill, this.edge);

  final Color fill;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(-1, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(-1, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    final line = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height);
    canvas.drawPath(
      line,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.fill != fill || old.edge != edge;
}

/// Opens the chat with Kai; [ask] is asked straight away.
Future<void> showCoachSheet(BuildContext context, {String? ask}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: CoachSheet(initialQuestion: ask),
    ),
  );
}

class _Message {
  const _Message(this.text, {required this.fromUser, this.reply});

  final String text;
  final bool fromUser;

  /// The answer's numbers, buttons and follow-ups.
  final CoachReply? reply;
}

/// A chat with the on-device assistant. It answers from the data on this
/// phone; nothing is sent anywhere.
class CoachSheet extends ConsumerStatefulWidget {
  const CoachSheet({super.key, this.initialQuestion});

  /// Asked as soon as the chat opens (from a tapped Kai bubble).
  final String? initialQuestion;

  @override
  ConsumerState<CoachSheet> createState() => _CoachSheetState();
}

class _CoachSheetState extends ConsumerState<CoachSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_Message>[];
  bool _thinking = false;
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    // Start loading the food and exercise lists at once, so the first
    // "calories in ..." or "how to do ..." question can be answered.
    ref.read(bundledFoodsProvider.future).ignore();
    ref.read(bundledExercisesProvider.future).ignore();
    final q = widget.initialQuestion;
    if (q != null && q.isNotEmpty) {
      // After the food list is in, so "calories in ..." can be answered.
      ref
          .read(bundledFoodsProvider.future)
          .then(
            (_) {
              if (mounted) _ask(q);
            },
            onError: (_) {
              if (mounted) _ask(q);
            },
          );
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (_reduceMotion) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _ask(String q) {
    final question = q.trim();
    if (question.isEmpty || _thinking) return;
    // The last answer goes along, so follow-ups like "and yesterday?" or
    // "is it healthy?" are understood.
    final previous = _messages.reversed
        .where((m) => !m.fromUser && m.reply != null)
        .map((m) => m.reply)
        .firstOrNull;
    final reply = CoachEngine.answer(
      question,
      ref.read(coachDataProvider),
      previous: previous,
    );
    setState(() {
      _messages.add(_Message(question, fromUser: true));
      _input.clear();
    });
    void show() {
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _messages.add(_Message(reply.text, fromUser: false, reply: reply));
      });
      _scrollToEnd();
    }

    // Answers are worked out at once; a brief "typing" beat keeps the reply
    // from snapping in. None when motion is off.
    if (_reduceMotion) {
      show();
    } else {
      setState(() => _thinking = true);
      _typing = Timer(const Duration(milliseconds: 180), show);
    }
    _scrollToEnd();
  }

  void _say(String text, {List<CoachAction> actions = const []}) {
    setState(
      () => _messages.add(
        _Message(
          text,
          fromUser: false,
          reply: actions.isEmpty ? null : CoachReply(text, actions: actions),
        ),
      ),
    );
    _scrollToEnd();
  }

  Future<void> _act(CoachAction a) async {
    switch (a.kind) {
      case CoachActionKind.logWater:
        final ml = a.amountMl ?? 250;
        await ref.read(waterLogProvider.notifier).addWater(ml);
        if (!mounted) return;
        final d = ref.read(coachDataProvider);
        _say(
          'Logged $ml ml. You are at ${d.waterMl} of ${d.waterGoalMl} ml'
          '${d.waterMl >= d.waterGoalMl ? '. Goal done!' : '.'}',
        );
      case CoachActionKind.logFood:
        final foods = ref.read(allFoodsProvider).value ?? const <FoodItem>[];
        final food = foods.where((f) => f.id == a.foodId).firstOrNull;
        if (food == null) return;
        final servings = a.servings;
        if (servings == null) {
          await showLogFoodSheet(context, ref, food, () {});
          return;
        }
        // One tap: the amount and meal were already in the question.
        final meal = a.meal ?? CoachSkills.mealFor(clock.now());
        final entry = await ref
            .read(foodLogProvider.notifier)
            .logFood(food: food, mealSlot: meal, servings: servings);
        if (!mounted) return;
        final d = ref.read(coachDataProvider);
        final left = d.kcalTarget - d.kcalEaten;
        _say(
          'Logged ${CoachFormat.short(food.name)} to ${meal.label.toLowerCase()}: '
          '${CoachFormat.n(entry.calories)} kcal. '
          '${left >= 0 ? '${CoachFormat.n(left)} kcal left today.' : '${CoachFormat.n(-left)} kcal over today.'}',
          actions: [
            CoachAction(CoachActionKind.undoFood, 'Undo', logId: entry.id),
          ],
        );
      case CoachActionKind.undoFood:
        final id = a.logId;
        if (id == null) return;
        await ref.read(foodLogProvider.notifier).removeFood(id);
        if (!mounted) return;
        _say('Removed. Nothing else changed.');
      case CoachActionKind.logWeight:
        final kg = a.weightKg;
        if (kg == null) return;
        await ref.read(weightEntriesProvider.notifier).logWeight(weightKg: kg);
        if (!mounted) return;
        final goal = ref.read(coachDataProvider).goalWeightKg;
        _say(
          'Saved ${CoachFormat.d1(kg)} kg for today.'
          '${goal == null ? '' : ' ${CoachFormat.d1((kg - goal).abs())} kg to your goal.'}',
        );
      case CoachActionKind.openFood:
        Navigator.of(context).pop();
        ref.read(navTabProvider.notifier).select(1);
        ref.read(foodSearchRequestProvider.notifier).request();
      case CoachActionKind.openWorkouts:
        Navigator.of(context).pop();
        ref.read(navTabProvider.notifier).select(2);
      case CoachActionKind.openProgress:
        Navigator.of(context).pop();
        ref.read(navTabProvider.notifier).select(3);
      case CoachActionKind.openCycle:
        final nav = Navigator.of(context);
        nav.pop();
        await showCycleScreen(nav.context);
      case CoachActionKind.openReliefHub:
        final nav = Navigator.of(context);
        nav.pop();
        await showReliefHub(nav.context);
      case CoachActionKind.openPlace:
        final place = a.place;
        if (place == null) return;
        final nav = Navigator.of(context);
        nav.pop();
        await _openPlace(nav.context, place);
    }
  }

  /// Takes the person to [place]: a tab and its sub-tab, or a page.
  Future<void> _openPlace(BuildContext ctx, CoachPlace place) async {
    final tabs = ref.read(navTabProvider.notifier);
    final pages = ref.read(pageRequestProvider.notifier);
    void tab(int t, [int? sub]) {
      // The sub-tab first, so a page built by the switch finds it.
      if (sub != null) pages.request(t, sub);
      tabs.select(t);
    }

    Future<void> summary(SummaryView v) => Navigator.of(ctx).push(
      MaterialPageRoute<void>(
        builder: (_) => DailySummaryScreen(initialView: v),
      ),
    );
    switch (place) {
      case CoachPlace.today:
        tab(AppTab.today);
      case CoachPlace.dailySummary:
        await summary(SummaryView.day);
      case CoachPlace.balanceWeek:
        await summary(SummaryView.week);
      case CoachPlace.balanceMonth:
        await summary(SummaryView.month);
      case CoachPlace.dailyLog:
        tab(AppTab.nutrition, 0);
      case CoachPlace.foodSearch:
        tab(AppTab.nutrition);
        ref.read(foodSearchRequestProvider.notifier).request();
      case CoachPlace.yourDiet:
        tab(AppTab.nutrition, 2);
      case CoachPlace.calculator:
        tab(AppTab.nutrition, 3);
      case CoachPlace.workoutsPlan:
        tab(AppTab.workouts, 0);
      case CoachPlace.exercises:
        tab(AppTab.workouts, 1);
      case CoachPlace.workoutHistory:
        tab(AppTab.workouts, 2);
      case CoachPlace.progress:
        tab(AppTab.profile, 0);
      case CoachPlace.recomp:
        tab(AppTab.profile, 1);
      case CoachPlace.settings:
        tab(AppTab.profile, 2);
      case CoachPlace.guide:
        tab(AppTab.profile, 3);
      case CoachPlace.editProfile:
        await openEditProfile(ctx);
      case CoachPlace.learn:
        await Navigator.of(ctx)
            .push(MaterialPageRoute<void>(builder: (_) => const LearnScreen()));
      case CoachPlace.tour:
        final profile = ref.read(userProfileProvider);
        AppTour.start(
          ctx,
          name: profile.name,
          selectTab: tabs.select,
          cycle: AppTour.cycleShown(
            profile,
            trackingOn: ref.read(cycleProvider).settings.enabled,
          ),
        );
      case CoachPlace.cycle:
        await showCycleScreen(ctx);
      case CoachPlace.reliefHub:
        await showReliefHub(ctx);
    }
  }

  /// Follow-up questions offered under the latest answer.
  List<String> get _followUps {
    final last = _messages.lastOrNull;
    if (last == null || last.fromUser || _thinking) {
      return const [];
    }
    return (last.reply?.followUps ?? const []).take(3).toList();
  }

  void _newChat() {
    setState(() {
      _typing?.cancel();
      _thinking = false;
      _messages.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final name = ref.watch(coachDataProvider.select((d) => d.name));
    final hour = clock.now().hour;
    final hello = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final greeting = name.isEmpty ? '$hello! 👋' : '$hello, $name! 👋';
    final followUps = _followUps;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(canReset: _messages.isNotEmpty, onNewChat: _newChat),
          Divider(height: 1, color: colors.outlineVariant),
          Expanded(
            child: _messages.isEmpty
                ? _Welcome(greeting: greeting, onAsk: _ask)
                : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      Gap.md,
                      Gap.md,
                      Gap.md,
                      Gap.sm,
                    ),
                    children: [
                      for (final m in _messages)
                        _Appear(
                          key: ObjectKey(m),
                          child: m.fromUser
                              ? _UserMessage(text: m.text)
                              : _BotMessage(
                                  child: _QuickReply(
                                    message: m,
                                    onAction: _act,
                                  ),
                                ),
                        ),
                      if (_thinking) const _BotMessage(child: _Dots()),
                      if (followUps.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(
                            left: _BotMessage.indent,
                            top: Gap.xxs,
                          ),
                          child: Wrap(
                            spacing: Gap.xs,
                            runSpacing: Gap.xs,
                            children: [
                              for (final q in followUps)
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(q),
                                  onPressed: () => _ask(q),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.md,
                Gap.xs,
                Gap.md,
                Gap.xs,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.md,
                      Gap.xxs,
                      Gap.xxs,
                      Gap.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(Radii.hero),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            textCapitalization: TextCapitalization.sentences,
                            onSubmitted: _ask,
                            style: text.bodyLarge,
                            decoration: const InputDecoration(
                              hintText: 'Ask anything…',
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: Gap.sm,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.xs),
                        IconButton.filled(
                          tooltip: 'Send',
                          onPressed: () => _ask(_input.text),
                          icon: const Icon(LucideIcons.arrowUp, size: 20),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.xxs),
                  Text(
                    'Uses your Fit One data. Not medical advice.',
                    textAlign: TextAlign.center,
                    style: text.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Title, a short promise and New chat.
class _Header extends StatelessWidget {
  const _Header({required this.canReset, required this.onNewChat});

  final bool canReset;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.xs, Gap.sm),
      child: Row(
        children: [
          const _Avatar(size: 40),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(CoachHello.botName, style: t.titleMedium),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: fit.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: Gap.xs),
                    Flexible(
                      child: Text(
                        'Your Fit One coach. Works offline',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (canReset)
            IconButton(
              tooltip: 'New chat',
              onPressed: onNewChat,
              icon: const Icon(LucideIcons.squarePen, size: 20),
            ),
        ],
      ),
    );
  }
}

/// The robot in a soft orange circle.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fit.accentText.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: RobotIcon(size: size * 0.62, color: fit.accentText),
    );
  }
}

/// The empty chat: greeting, topics and sample questions.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.greeting, required this.onAsk});

  final String greeting;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xl, Gap.lg, Gap.md),
      children: [
        const Center(child: _Avatar(size: 64)),
        const SizedBox(height: Gap.md),
        Text(greeting, textAlign: TextAlign.center, style: t.headlineSmall),
        const SizedBox(height: Gap.xxs),
        Text(
          'I\'m ${CoachHello.botName}, your Fit One coach. Ask about food, '
          'workouts or your numbers, or log things. English or Manglish.',
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.xl),
        _TopicGrid(onTap: onAsk),
        const SizedBox(height: Gap.xl),
        Text('Try asking', style: t.titleSmall),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            for (final q in const [
              'Log 2 chapati for dinner',
              'Puttu vs appam',
              'What did I eat yesterday?',
              'Chest workout',
              'Burn off a porotta',
              'High protein veg foods',
            ])
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  LucideIcons.cornerDownRight,
                  size: 14,
                  color: colors.onSurfaceVariant,
                ),
                label: Text(q),
                onPressed: () => onAsk(q),
              ),
          ],
        ),
      ],
    );
  }
}

/// Fades and lifts a new message in once; still when motion is off.
class _Appear extends StatefulWidget {
  const _Appear({super.key, required this.child});

  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.short,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(
      parent: _c,
      curve: Motion.emphasizedDecelerate,
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curve),
        child: widget.child,
      ),
    );
  }
}

class _UserMessage extends StatelessWidget {
  const _UserMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(left: Gap.xxl, bottom: Gap.md),
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.sm,
        ),
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(Radii.card),
            topRight: Radius.circular(Radii.card),
            bottomLeft: Radius.circular(Radii.card),
            bottomRight: Radius.circular(6),
          ),
        ),
        child: Text(
          text,
          style: context.text.bodyLarge?.copyWith(color: colors.onPrimary),
        ),
      ),
    );
  }
}

/// A bot message: small robot on the left, the answer on the page (no
/// bubble), so long answers read like a page, not a speech balloon.
class _BotMessage extends StatelessWidget {
  const _BotMessage({required this.child});

  final Widget child;

  static const double _avatar = 28;
  static const double indent = _avatar + Gap.sm;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Avatar(size: _avatar),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// A quick (rule) answer with its Copy button.
class _QuickReply extends StatelessWidget {
  const _QuickReply({required this.message, required this.onAction});

  final _Message message;
  final ValueChanged<CoachAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ReplyBody(
          text: message.text,
          reply: message.reply,
          onAction: onAction,
        ),
        // Answers get Copy; the app's own notes ("Logged ...") do not.
        if (message.reply?.topic != null || (message.reply?.title != null))
          _ReplyTools(text: message.text),
      ],
    );
  }
}

/// Copy for an answer.
class _ReplyTools extends StatelessWidget {
  const _ReplyTools({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return IconTheme.merge(
      data: IconThemeData(color: context.colors.onSurfaceVariant),
      child: _CopyButton(text: text),
    );
  }
}

/// An answer: the facts card (title and numbers), the text (lines starting
/// with • become bullet rows) and action buttons.
class _ReplyBody extends StatelessWidget {
  const _ReplyBody({required this.text, this.reply, required this.onAction});

  final String text;
  final CoachReply? reply;
  final ValueChanged<CoachAction> onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final r = reply;
    final body = t.bodyLarge;
    final lines = text.split('\n');
    // A card only when there are numbers; a title alone is a heading.
    final hasFacts = r != null && r.stats.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hasFacts && r?.title != null) ...[
          Text(r!.title!, style: t.titleSmall?.copyWith(color: fit.accentText)),
          const SizedBox(height: Gap.xs),
        ],
        if (hasFacts) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Gap.sm),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(Gap.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.title != null)
                  Text(
                    r.title!,
                    style: t.titleSmall?.copyWith(color: fit.accentText),
                  ),
                if (r.title != null && r.stats.isNotEmpty)
                  const SizedBox(height: Gap.xs),
                if (r.stats.isNotEmpty)
                  Wrap(
                    spacing: Gap.lg,
                    runSpacing: Gap.xs,
                    children: [
                      for (final s in r.stats)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.value,
                              style: t.titleMedium?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              s.label,
                              style: t.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.sm),
        ],
        for (final line in lines)
          if (line.trim().isEmpty)
            const SizedBox(height: Gap.xs)
          else if (line.startsWith('• '))
            Padding(
              padding: const EdgeInsets.only(top: Gap.xxs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 9, right: Gap.xs),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: fit.accentText,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(child: Text(line.substring(2), style: body)),
                ],
              ),
            )
          else
            Text(line, style: body),
        if (r != null && r.actions.isNotEmpty) ...[
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (final a in r.actions)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  ),
                  onPressed: () => onAction(a),
                  icon: Icon(switch (a.kind) {
                    CoachActionKind.logWater => LucideIcons.droplet,
                    CoachActionKind.logFood => LucideIcons.utensils,
                    CoachActionKind.logWeight => LucideIcons.scale,
                    CoachActionKind.undoFood => LucideIcons.undo2,
                    CoachActionKind.openFood => LucideIcons.search,
                    CoachActionKind.openWorkouts => LucideIcons.dumbbell,
                    CoachActionKind.openProgress => LucideIcons.chartLine,
                    CoachActionKind.openCycle => LucideIcons.calendarHeart,
                    CoachActionKind.openReliefHub => LucideIcons.heartHandshake,
                    CoachActionKind.openPlace => LucideIcons.arrowUpRight,
                  }, size: 16),
                  label: Text(a.label),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.text});

  final String text;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _copied ? 'Copied' : 'Copy',
      visualDensity: VisualDensity.compact,
      iconSize: 16,
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: widget.text));
        if (!mounted) return;
        setState(() => _copied = true);
        _reset?.cancel();
        _reset = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _copied = false);
        });
      },
      icon: Icon(_copied ? LucideIcons.check : LucideIcons.copy),
    );
  }
}

/// Six topics as compact tiles: tinted icon and a label.
class _TopicGrid extends StatelessWidget {
  const _TopicGrid({required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final t = context.text;
    final colors = context.colors;
    const icons = [
      LucideIcons.sun,
      LucideIcons.target,
      LucideIcons.utensils,
      LucideIcons.dumbbell,
      LucideIcons.calendarDays,
      LucideIcons.personStanding,
    ];
    final tints = [
      fit.calories,
      fit.accentText,
      fit.protein,
      fit.steps,
      fit.water,
      fit.carbs,
    ];
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: Gap.xs,
        crossAxisSpacing: Gap.xs,
        mainAxisExtent: 76,
      ),
      children: [
        for (var i = 0; i < CoachEngine.topics.length; i++)
          Material(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(Gap.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(Gap.md),
              onTap: () => onTap(CoachEngine.topics[i].$2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icons[i], size: 20, color: tints[i]),
                  const SizedBox(height: Gap.xs),
                  Text(CoachEngine.topics[i].$1, style: t.labelLarge),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Three dots that pulse while the reply is being written.
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Fit One is typing',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                decoration: BoxDecoration(
                  color: colors.onSurfaceVariant.withValues(
                    alpha: (_c.value * 3).floor() % 3 == i ? 1.0 : 0.35,
                  ),
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
