import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/cycle_models.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/coach_skills.dart';
import '../../core/widgets/undo_snack_bar.dart';
import 'exercise_video_sheet.dart';
import 'pose_figure.dart';

Future<void> showReliefHub(BuildContext context, {int tab = 0}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReliefHubScreen(initialTab: tab)),
    );

/// Comfort for period days: foods (log in one tap), gentle guided moves
/// and practical tips.
class ReliefHubScreen extends ConsumerWidget {
  const ReliefHubScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relief = ref.watch(cycleReliefProvider);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Relief hub'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Foods'),
              Tab(text: 'Exercises'),
              Tab(text: 'Tips'),
            ],
          ),
        ),
        body: relief.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Could not load the relief guide.')),
          data: (r) => TabBarView(
            children: [
              _FoodsTab(foods: r.foods),
              _ExercisesTab(exercises: r.exercises),
              _TipsTab(relief: r),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoodsTab extends ConsumerWidget {
  const _FoodsTab({required this.foods});

  final List<ReliefFoodItem> foods;

  Future<void> _log(
    BuildContext context,
    WidgetRef ref,
    ReliefFoodItem f,
  ) async {
    final catalog = ref.read(allFoodsProvider).value ?? const <FoodItem>[];
    final food =
        catalog.where((c) => c.id == f.foodId).firstOrNull ??
        FoodItem(
          id: 'relief_${f.id}',
          name: f.name,
          category: 'Relief',
          servingLabel: f.serving,
          servingGrams: 100,
          calories: f.kcal,
          proteinG: f.proteinG,
          carbsG: f.carbsG,
          fatG: f.fatG,
          note: f.why,
          approximate: true,
        );
    final meal = CoachSkills.mealFor(DateTime.now());
    final entry = await ref
        .read(foodLogProvider.notifier)
        .logFood(food: food, mealSlot: meal);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        fitSnackBar(
          content: Text('Logged ${f.name} to ${meal.label.toLowerCase()}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                ref.read(foodLogProvider.notifier).removeFood(entry.id),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.text;
    final fit = context.fit;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        Text(
          'Foods that may ease cramps, bloating or tiredness. Tap + Log to add one to today\'s food log.',
          style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.sm),
        for (final f in foods)
          Card(
            margin: const EdgeInsets.only(bottom: Gap.xs),
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(f.name, style: t.titleSmall),
                            Text(
                              '${f.serving}  ·  ${CoachFormat.n(f.kcal)} kcal',
                              style: t.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _log(context, ref, f),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: Text('Log', semanticsLabel: 'Log ${f.name}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.xxs,
                    runSpacing: Gap.xxs,
                    children: [
                      if (f.kerala) _Tag(text: 'Kerala', color: fit.accentText),
                      for (final n in f.nutrients)
                        _Tag(text: n, color: fit.steps),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(f.why, style: t.bodyMedium),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(Gap.xs),
    ),
    child: Text(text, style: context.text.labelSmall),
  );
}

class _ExercisesTab extends StatelessWidget {
  const _ExercisesTab({required this.exercises});

  final List<ReliefExercise> exercises;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        Text(
          'Gentle moves for cramps and a stiff lower back. Tap play for a guided session with breathing.',
          style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.sm),
        for (final (i, e) in exercises.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: Gap.xs),
            child: InkWell(
              borderRadius: Radii.cardBorder,
              onTap: () => showExerciseVideo(context, exercises, i),
              child: Padding(
                padding: const EdgeInsets.all(Gap.sm),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(Gap.sm),
                      ),
                      child: PoseFigure(poseId: e.poseId, size: 64),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.name, style: t.titleSmall),
                          Text(
                            '${e.target}  ·  ${e.seconds >= 120 ? '${e.seconds ~/ 60} min' : '${e.seconds} s'}',
                            style: t.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          Text(e.breathing, style: t.labelSmall),
                        ],
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Play ${e.name}',
                      onPressed: () => showExerciseVideo(context, exercises, i),
                      icon: const Icon(LucideIcons.play),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TipsTab extends StatelessWidget {
  const _TipsTab({required this.relief});

  final CycleRelief relief;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        for (final tip in relief.tips)
          Card(
            margin: const EdgeInsets.only(bottom: Gap.xs),
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tip.title,
                    style: t.titleSmall?.copyWith(color: fit.accentText),
                  ),
                  const SizedBox(height: Gap.xxs),
                  Text(tip.text, style: t.bodyMedium),
                ],
              ),
            ),
          ),
        const SizedBox(height: Gap.sm),
        CycleDisclaimer(relief: relief),
      ],
    );
  }
}

/// "Not medical advice", when to see a doctor, and the sources.
class CycleDisclaimer extends StatelessWidget {
  const CycleDisclaimer({super.key, required this.relief});

  final CycleRelief relief;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    return Card(
      color: colors.surfaceContainerHigh,
      child: Theme(
        data: Theme.of(context)
            .copyWith(dividerColor: colors.surfaceContainerHigh),
        child: ExpansionTile(
          leading: Icon(
            LucideIcons.stethoscope,
            color: colors.onSurfaceVariant,
          ),
          title: Text('When to see a doctor', style: t.titleSmall),
          subtitle: Text(
            'Wellness guidance, not a diagnosis or contraception.',
            style: t.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          // At the bottom of the page the list opens below the screen
          // edge: scroll it up into view once it has opened.
          onExpansionChanged: (open) {
            if (!open) return;
            Future<void>.delayed(Motion.short + Motion.tap, () {
              if (!context.mounted) return;
              Scrollable.ensureVisible(
                context,
                duration: motionDuration(context, Motion.medium),
                curve: Motion.standard,
                alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              );
            });
          },
          childrenPadding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in relief.seeDoctor)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xxs),
                child: Text('• $s', style: t.bodyMedium),
              ),
            const SizedBox(height: Gap.xs),
            Text('Sources: ${relief.sources.join('; ')}.', style: t.labelSmall),
          ],
        ),
      ),
    );
  }
}
