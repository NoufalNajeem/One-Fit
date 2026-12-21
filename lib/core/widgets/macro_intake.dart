import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/fit_providers.dart';
import '../utils/health_calculators.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import 'pressable.dart';
import 'progress_ring.dart';

/// Full-width calories section for Today, no box around it: one straight bar
/// with eaten and target under it.
class CalorieIntakeCard extends StatelessWidget {
  const CalorieIntakeCard({
    super.key,
    required this.totals,
    required this.plan,
    this.onTap,
  });

  final DailyNutritionTotals totals;
  final NutritionPlan plan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final fmt = NumberFormat.decimalPattern();
    final left = (plan.targetCalories - totals.calories).round();
    final over = left < 0;
    final color = over ? context.colors.error : fit.calories;
    return MergeSemantics(
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(LucideIcons.flame, color: color, size: 18),
                  ),
                  const SizedBox(width: Gap.xs),
                  Expanded(
                    child: Text(
                      'Calories',
                      style: text.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: fmt.format(left.abs()),
                              style: text.titleLarge?.copyWith(color: color),
                            ),
                            TextSpan(
                              text: over ? ' kcal over' : ' kcal left',
                              style: text.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(Gap.xs),
                child: LinearProgressIndicator(
                  value: plan.targetCalories <= 0
                      ? 0
                      : (totals.calories / plan.targetCalories).clamp(0.0, 1.0),
                  minHeight: 12,
                  backgroundColor: fit.ringTrack,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: fmt.format(totals.calories.round()),
                              style: text.titleMedium?.copyWith(color: color),
                            ),
                            TextSpan(text: ' eaten', style: text.labelMedium),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'of ${fmt.format(plan.targetCalories.round())} kcal',
                    style: text.labelMedium,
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

/// One line of text that shrinks to fit the width but always takes the same
/// height, so the rings in a row never shift when one caption is longer.
Widget _fixedLine(
  BuildContext context,
  TextStyle? style,
  double lineHeight,
  String value,
) {
  final h = MediaQuery.textScalerOf(context)
      .scale((style?.fontSize ?? 12) * lineHeight);
  return SizedBox(
    height: h,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(value, style: style, maxLines: 1),
    ),
  );
}

/// One column of the Today ring row: name and goal on top, a ring with the
/// value (and its unit) inside, and one line or widget underneath. Every column
/// has the same fixed-height rows, so rings line up at any text size.
class StatRing extends StatelessWidget {
  const StatRing({
    super.key,
    required this.label,
    required this.caption,
    required this.value,
    required this.unit,
    required this.progress,
    required this.color,
    required this.semanticsLabel,
    this.bottomText,
    this.bottomWidget,
    this.bottomColor,
    this.onTap,
  });

  final String label;

  /// Small line under the name, for example "of 2,700 ml".
  final String caption;

  /// Big text inside the ring.
  final String value;

  /// Small text under [value], inside the ring. Empty hides it.
  final String unit;

  /// 0 to 1 (more than 1 is drawn as a full ring).
  final double progress;
  final Color color;
  final String semanticsLabel;
  final String? bottomText;

  /// Replaces [bottomText], for example a quick-add button.
  final Widget? bottomWidget;
  final Color? bottomColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final column = Column(
      children: [
        _fixedLine(context, text.labelLarge, 1.4, label),
        _fixedLine(context, text.labelSmall, 1.5, caption),
        const SizedBox(height: Gap.xs),
        LayoutBuilder(
          builder: (context, c) {
            // 5% smaller than the column, so the gap between rings is wider.
            final size = (c.maxWidth * 0.95).clamp(46.0, 88.0);
            return ProgressRing(
              size: size,
              stroke: size < 64 ? 6 : 8,
              progress: progress.clamp(0.0, 1.0),
              color: color,
              trackColor: fit.ringTrack,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        value,
                        style: text.titleMedium?.copyWith(color: color),
                      ),
                      if (unit.isNotEmpty) Text(unit, style: text.labelSmall),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: Gap.xs),
        if (bottomWidget != null)
          bottomWidget!
        else
          _fixedLine(
            context,
            text.labelSmall?.copyWith(color: bottomColor),
            1.5,
            bottomText ?? ' ',
          ),
      ],
    );
    return Semantics(
      label: semanticsLabel,
      button: onTap != null,
      child: onTap == null
          ? ExcludeSemantics(child: column)
          : Pressable(
              onTap: onTap,
              child: ExcludeSemantics(child: column),
            ),
    );
  }
}

/// Protein, carbs and fat as three equal rings, the same size and layout as the
/// Water / Active / Weight rings on Today: name and target on top, grams eaten
/// inside, and what is left (or over) underneath. Used in Nutrition.
class MacroRingsRow extends StatelessWidget {
  const MacroRingsRow({super.key, required this.totals, required this.plan});

  final DailyNutritionTotals totals;
  final NutritionPlan plan;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _macroRing(
            context,
            label: 'Protein',
            eaten: totals.proteinG,
            target: plan.proteinGrams,
            overAfter: plan.proteinPlan.maxGrams,
            color: fit.protein,
          ),
        ),
        const SizedBox(width: Gap.xs),
        Expanded(
          child: _macroRing(
            context,
            label: 'Carbs',
            eaten: totals.carbsG,
            target: plan.carbsGrams,
            color: fit.carbs,
          ),
        ),
        const SizedBox(width: Gap.xs),
        Expanded(
          child: _macroRing(
            context,
            label: 'Fat',
            eaten: totals.fatG,
            target: plan.fatGrams,
            color: fit.fat,
          ),
        ),
      ],
    );
  }

  Widget _macroRing(
    BuildContext context, {
    required String label,
    required double eaten,
    required double target,
    required Color color,
    double? overAfter,
  }) {
    final fmt = NumberFormat.decimalPattern();
    final limit = overAfter ?? target;
    final over = eaten - limit > 1 ? eaten - limit : 0.0;
    final left = target - eaten;
    final detail = over > 0
        ? '${fmt.format(over.round())} over'
        : left > 0.5
        ? '${fmt.format(left.round())} left'
        : 'Goal met';
    final ringColor = over > 0 ? context.colors.error : color;
    return StatRing(
      label: label,
      caption: 'of ${fmt.format(target.round())} g',
      value: fmt.format(eaten.round()),
      unit: '',
      progress: target <= 0 ? 0 : eaten / target,
      color: ringColor,
      bottomText: detail,
      bottomColor: over > 0 ? context.colors.error : null,
      semanticsLabel:
          '$label ${eaten.round()} of ${target.round()} grams, $detail',
    );
  }
}
