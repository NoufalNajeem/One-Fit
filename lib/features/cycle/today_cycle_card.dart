import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/cycle_calculator.dart';
import 'cycle_ring.dart';
import 'cycle_screen.dart';
import 'cycle_setup_sheet.dart';

/// Today's cycle card: day, phase and a training tip when tracking is on;
/// a gentle, dismissible setup offer for women who have not set it up;
/// nothing otherwise. Brings its own top spacing.
class TodayCycleCard extends ConsumerWidget {
  const TodayCycleCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cycleProvider);
    final status = ref.watch(cycleStatusProvider);
    final t = context.text;
    final colors = context.colors;
    final fit = context.fit;
    if (state.settings.enabled && status != null) {
      final relief = ref.watch(cycleReliefProvider).value;
      final today = CycleCalculator.dateOnly(DateTime.now());
      final tip = relief == null
          ? null
          : adaptiveTrainingTip(
              relief.guideFor(status.phase),
              state.logs[FitStorage.dateKey(today)],
            );
      final color = phaseColor(context, status.phase);
      return Padding(
        padding: const EdgeInsets.only(top: Gap.sm),
        child: Card(
          child: InkWell(
            borderRadius: Radii.cardBorder,
            onTap: () => showCycleScreen(context),
            child: Padding(
              padding: Insets.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Text('${status.day}', style: t.titleMedium),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cycle day ${status.day}, ${status.phase.label.toLowerCase()}',
                          style: t.titleSmall,
                        ),
                        Text(
                          CycleCalculator.headline(status, today),
                          style: t.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (tip != null) ...[
                          const SizedBox(height: Gap.xxs),
                          Text(
                            tip,
                            style: t.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final female = ref.watch(
      userProfileProvider.select((p) => p.sex == BiologicalSex.female),
    );
    if (state.settings.enabled &&
        status == null &&
        !state.settings.promptDismissed) {
      // Tracking is on (set up as a woman) but no period is known yet.
      return Padding(
        padding: const EdgeInsets.only(top: Gap.sm),
        child: Card(
          color: fit.accentText.withValues(alpha: 0.08),
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.calendarHeart, color: fit.accentText),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(
                        'When did your last period start?',
                        style: t.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xxs),
                Text(
                  'Cycle tracking is on. Add the first day of your last period to see your phase and get a reminder before the next one.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: Gap.xs),
                Row(
                  children: [
                    FilledButton.tonal(
                      onPressed: () => showCycleSetupSheet(context),
                      child: const Text('Add date'),
                    ),
                    const SizedBox(width: Gap.xs),
                    TextButton(
                      onPressed: () =>
                          ref.read(cycleProvider.notifier).dismissPrompt(),
                      child: const Text('Later'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!female || state.settings.enabled || state.settings.promptDismissed) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Card(
        color: fit.accentText.withValues(alpha: 0.08),
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.calendarHeart, color: fit.accentText),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text('Track your cycle?', style: t.titleSmall),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxs),
              Text(
                'Phase-aware training tips, comfort food and moves for period days, and a heads-up before your period. Private, on this phone.',
                style: t.bodySmall,
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  FilledButton.tonal(
                    onPressed: () => showCycleSetupSheet(context),
                    child: const Text('Set up'),
                  ),
                  const SizedBox(width: Gap.xs),
                  TextButton(
                    onPressed: () =>
                        ref.read(cycleProvider.notifier).dismissPrompt(),
                    child: const Text('Not now'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
