import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/burn_providers.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/coach_engine.dart';

/// Today's data gathered for the assistant.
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
  final now = DateTime.now();
  final today = FitStorage.dateKey(now);
  final weekStart = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final done = sessions.where((s) => !s.isInProgress && s.completedSets > 0);
  final todayDone = done
      .where((s) => FitStorage.dateKey(s.startedAt) == today)
      .toList();

  final kcalLeft = plan.targetCalories - totals.calories;
  final preferKerala = profile.cuisinePreference == CuisinePreference.kerala;
  double score(FoodItem f) =>
      f.proteinG / f.calories +
      (preferKerala && f.cuisine == 'kerala' ? 0.02 : 0.0);
  final suggestions =
      foods
          .where(
            (f) =>
                f.proteinG >= 8 &&
                f.calories > 0 &&
                f.calories <= kcalLeft &&
                f.category != 'Fats & Oils',
          )
          .toList()
        ..sort((a, b) => score(b).compareTo(score(a)));

  return CoachData(
    name: profile.name.trim().split(RegExp(r'\s+')).first,
    now: now,
    goal: profile.goalType,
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
  );
});

/// The small robot button that opens the assistant.
class CoachButton extends StatelessWidget {
  const CoachButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      tooltip: 'Ask Fit One',
      onPressed: () => showCoachSheet(context),
      icon: Icon(LucideIcons.bot, color: context.fit.accentText),
    );
  }
}

Future<void> showCoachSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        const FractionallySizedBox(heightFactor: 0.9, child: CoachSheet()),
  );
}

class _Message {
  const _Message(
    this.text, {
    required this.fromUser,
    this.followUps = const [],
  });

  final String text;
  final bool fromUser;
  final List<String> followUps;
}

/// A chat with the on-device assistant. It answers from today's data on this
/// phone; nothing is sent anywhere.
class CoachSheet extends ConsumerStatefulWidget {
  const CoachSheet({super.key});

  @override
  ConsumerState<CoachSheet> createState() => _CoachSheetState();
}

class _CoachSheetState extends ConsumerState<CoachSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final List<_Message> _messages = [
    _Message(
      'Hi ${ref.read(coachDataProvider).name}! Ask me about your day: '
      'calories, protein, water, steps, heart rate, sleep or what to eat next.',
      fromUser: false,
      followUps: CoachEngine.starterQuestions,
    ),
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ask(String q) {
    final question = q.trim();
    if (question.isEmpty) return;
    final reply = CoachEngine.answer(question, ref.read(coachDataProvider));
    setState(() {
      _messages
        ..add(_Message(question, fromUser: true))
        ..add(
          _Message(reply.text, fromUser: false, followUps: reply.followUps),
        );
      _input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final reduce = MediaQuery.disableAnimationsOf(context);
      final end = _scroll.position.maxScrollExtent;
      if (reduce) {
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

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final last = _messages.last;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xs),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: fit.accentText.withValues(alpha: 0.14),
                  foregroundColor: fit.accentText,
                  child: const Icon(LucideIcons.bot),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ask Fit One', style: text.titleLarge),
                      Text(
                        'Answers from your data on this phone. Not medical advice.',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(Gap.md),
              itemCount: _messages.length,
              itemBuilder: (_, i) {
                final m = _messages[i];
                return Align(
                  alignment: m.fromUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    margin: const EdgeInsets.only(bottom: Gap.xs),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm,
                      vertical: Gap.xs,
                    ),
                    decoration: BoxDecoration(
                      color: m.fromUser
                          ? colors.primary
                          : colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(Radii.input),
                        topRight: const Radius.circular(Radii.input),
                        bottomLeft: Radius.circular(
                          m.fromUser ? Radii.input : 4,
                        ),
                        bottomRight: Radius.circular(
                          m.fromUser ? 4 : Radii.input,
                        ),
                      ),
                    ),
                    child: Text(
                      m.text,
                      style: text.bodyMedium?.copyWith(
                        color: m.fromUser ? colors.onPrimary : colors.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (last.followUps.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                children: [
                  for (final q in last.followUps)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: ActionChip(
                        label: Text(q),
                        onPressed: () => _ask(q),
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
                Gap.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _ask,
                      decoration: const InputDecoration(
                        hintText: 'Ask about your day…',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: () => _ask(_input.text),
                    icon: const Icon(LucideIcons.send),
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
