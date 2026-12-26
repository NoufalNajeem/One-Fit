import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

/// Shown while a signed-in account's data comes down to this phone.
class RestoringScreen extends StatelessWidget {
  const RestoringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Gap.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.cloudDownload,
                  size: 48,
                  color: colors.primary,
                ),
                const SizedBox(height: Gap.lg),
                Text('Getting your data', style: text.headlineSmall),
                const SizedBox(height: Gap.xs),
                Text(
                  'Bringing your logs, workouts and goals to this phone.',
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Gap.xl),
                const SizedBox(width: 200, child: LinearProgressIndicator()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
