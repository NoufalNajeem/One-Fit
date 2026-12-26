import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/fitness_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// A small still picture of an exercise (its first picture). Shows a
/// dumbbell icon when there is no picture.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exercise, this.size = 56});

  final Exercise exercise;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final paths = exercise.imageAssetPaths;
    final cache = (size * MediaQuery.devicePixelRatioOf(context)).round();
    Widget fallback() => Icon(
      LucideIcons.dumbbell,
      size: size * 0.45,
      color: colors.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // The pictures have white backgrounds; a white tile keeps them
          // tidy in dark mode too.
          color: paths.isEmpty
              ? colors.surfaceContainerHigh
              : AppColors.lightSurfaceContainer,
          borderRadius: BorderRadius.circular(Gap.sm),
        ),
        alignment: Alignment.center,
        child: paths.isEmpty
            ? fallback()
            : Image.asset(
                paths.first,
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: cache,
                errorBuilder: (_, _, _) => fallback(),
              ),
      ),
    );
  }
}
