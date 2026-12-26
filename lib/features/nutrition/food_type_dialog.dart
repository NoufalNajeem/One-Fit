import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/diet_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../tour/app_tour.dart';

/// Whether Nutrition asks "What do you eat?" by itself. Off in widget
/// tests, so it never covers a screen a test is checking.
bool askFoodTypeAuto =
    kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

/// The icon for a food type.
IconData foodTypeIcon(DietPattern p) => switch (p) {
  DietPattern.vegan => LucideIcons.sprout,
  DietPattern.veg => LucideIcons.leaf,
  DietPattern.egg => LucideIcons.egg,
  DietPattern.nonveg => LucideIcons.drumstick,
};

/// Short words for chips ("Veg", "Non-veg").
String foodTypeShort(DietPattern p) => switch (p) {
  DietPattern.vegan => 'Vegan',
  DietPattern.veg => 'Veg',
  DietPattern.egg => 'Veg + egg',
  DietPattern.nonveg => 'Non-veg',
};

/// Asks once, the first time Nutrition opens after setup (not during the
/// first-run tour), and saves the answer to the profile.
Future<void> maybeAskFoodType(BuildContext context, WidgetRef ref) async {
  if (!askFoodTypeAuto || AppTour.isShowing) return;
  final profile = ref.read(userProfileProvider);
  if (!profile.onboardingComplete || profile.foodPattern != null) return;
  final picked = await showFoodTypeDialog(context);
  if (picked == null) return;
  final now = ref.read(userProfileProvider);
  await ref
      .read(userProfileProvider.notifier)
      .updateProfile(now.copyWith(foodPattern: picked));
}

/// "Veg or non-veg?" as a popup: one tap picks. "Show all foods" counts as
/// non-veg (nothing hidden).
Future<DietPattern?> showFoodTypeDialog(
  BuildContext context, {
  DietPattern? current,
}) => showDialog<DietPattern>(
  context: context,
  barrierDismissible: current != null,
  builder: (dlg) {
    final colors = dlg.colors;
    final text = dlg.text;
    Widget option(DietPattern p) {
      final selected = current == p;
      return Padding(
        padding: const EdgeInsets.only(bottom: Gap.xs),
        child: Material(
          color: selected
              ? colors.primary.withValues(alpha: 0.10)
              : colors.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: Radii.inputBorder,
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: InkWell(
            borderRadius: Radii.inputBorder,
            onTap: () => Navigator.of(dlg).pop(p),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.sm,
                vertical: Gap.sm,
              ),
              child: Row(
                children: [
                  Icon(foodTypeIcon(p), color: dlg.fit.accentText),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.label, style: text.titleSmall),
                        Text(
                          p.subtitle,
                          style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(LucideIcons.check, size: 18, color: colors.primary),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AlertDialog(
      icon: Icon(LucideIcons.utensils, color: colors.primary, size: 32),
      title: const Text('What do you eat?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Food search and Kai\'s suggestions follow this. Change it any time in Profile > Settings.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.md),
            for (final p in const [
              DietPattern.veg,
              DietPattern.egg,
              DietPattern.nonveg,
              DietPattern.vegan,
            ])
              option(p),
          ],
        ),
      ),
      actions: [
        if (current == null)
          TextButton(
            onPressed: () => Navigator.of(dlg).pop(DietPattern.nonveg),
            child: const Text('Show all foods'),
          )
        else
          TextButton(
            onPressed: () => Navigator.of(dlg).pop(),
            child: const Text('Cancel'),
          ),
      ],
    );
  },
);
