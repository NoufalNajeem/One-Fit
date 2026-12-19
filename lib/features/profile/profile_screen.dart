import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sensor_health_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/app_info.dart';
import '../../core/widgets/profile_avatar.dart';
import '../recomp/recomp_screen.dart';
import '../progress/progress_screen.dart';
import '../learn/learn_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final profile = ref.watch(userProfileProvider);
    
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;

    Future<void> updateProfile(UserProfile next) async {
      await ref.read(userProfileProvider.notifier).updateProfile(next);
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: Column(
          children: [
            const _ProfileHeader(),
            const TabBar(
              tabs: [
                Tab(text: 'Settings'),
                Tab(text: 'Progress'),
                Tab(text: 'Recomp'),
              ],
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.sm,
                Gap.lg,
                Gap.huge + Gap.xl,
              ),
              children: [
Card(
                  child: Padding(
                    padding: Insets.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Display and units', style: text.titleMedium),
                        const SizedBox(height: Gap.sm),
                        SegmentedButton<UnitSystem>(
                          segments: const [
                            ButtonSegment(
                              value: UnitSystem.metric,
                              label: Text('Metric'),
                            ),
                            ButtonSegment(
                              value: UnitSystem.imperial,
                              label: Text('Imperial'),
                            ),
                          ],
                          selected: {profile.unitSystem},
                          onSelectionChanged: (s) => ref
                              .read(userProfileProvider.notifier)
                              .updateProfile(
                                profile.copyWith(unitSystem: s.first),
                              ),
                        ),
                        const SizedBox(height: Gap.sm),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(
                            isDark ? LucideIcons.moon : LucideIcons.sun,
                            color: fit.accentText,
                          ),
                          title: const Text('Dark theme'),
                          value: isDark,
                          onChanged: (v) => ref
                              .read(themeModeProvider.notifier)
                              .setDarkMode(v),
                        ),
                        const SizedBox(height: Gap.xs),
                        Text('Food preference', style: text.labelSmall),
                        const SizedBox(height: Gap.xs),
                        Wrap(
                          spacing: Gap.xs,
                          runSpacing: Gap.xs,
                          children: CuisinePreference.values.map((c) {
                            return ChoiceChip(
                              label: Text(c.label),
                              selected: profile.cuisinePreference == c,
                              onSelected: (_) => updateProfile(
                                profile.copyWith(cuisinePreference: c),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Card(
                  child: Padding(
                    padding: Insets.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Goals and alerts', style: text.titleMedium),
                        const SizedBox(height: Gap.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Daily step goal'),
                            Text(
                              '${numFmt.format(profile.dailyStepGoal)} steps',
                              style: text.labelLarge?.copyWith(
                                color: fit.steps,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: profile.dailyStepGoal.toDouble(),
                          min: 3000,
                          max: 20000,
                          divisions: 17,
                          onChanged: (v) => ref
                              .read(userProfileProvider.notifier)
                              .updateProfile(
                                profile.copyWith(dailyStepGoal: v.round()),
                              ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Water reminders'),
                          subtitle: Text(
                            'Every ${profile.waterIntervalMinutes} min (${profile.wakingStartHour}:00–${profile.wakingEndHour}:00)',
                          ),
                          value: profile.waterRemindersEnabled,
                          onChanged: (v) async {
                            if (v) {
                              await NotificationService.instance
                                  .requestPermissions();
                            }
                            await updateProfile(
                              profile.copyWith(waterRemindersEnabled: v),
                            );
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Idle move alerts'),
                          subtitle: Text(
                            'In-app while active; background move notification after ${profile.idleAlertMinutes} min (waking hours)',
                          ),
                          value: profile.idleAlertsEnabled,
                          onChanged: (v) async {
                            if (v) {
                              await NotificationService.instance
                                  .requestPermissions();
                            }
                            await updateProfile(
                              profile.copyWith(idleAlertsEnabled: v),
                            );
                          },
                        ),
                        Slider(
                          value: profile.idleAlertMinutes.toDouble(),
                          min: 45,
                          max: 60,
                          divisions: 3,
                          onChanged: (v) => updateProfile(
                            profile.copyWith(idleAlertMinutes: v.round()),
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Weekly check-in reminder'),
                          subtitle: const Text(
                            'Sunday at 9:00, to log weight and waist',
                          ),
                          value: profile.measurementReminderEnabled,
                          onChanged: (v) async {
                            if (v) {
                              await NotificationService.instance
                                  .requestPermissions();
                            }
                            await updateProfile(
                              profile.copyWith(measurementReminderEnabled: v),
                            );
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Evening summary notification'),
                          subtitle: Text(
                            'Daily steps, water, and workout check-in at ${profile.wakingEndHour - 2}:00',
                          ),
                          value: profile.dailySummaryEnabled,
                          onChanged: (v) async {
                            if (v) {
                              await NotificationService.instance
                                  .requestPermissions();
                            }
                            await updateProfile(
                              profile.copyWith(dailySummaryEnabled: v),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(LucideIcons.bookOpen, color: fit.protein),
                        title: const Text('Learn & guides'),
                        subtitle: const Text(
                          'Protein guide, daily tips, warm-up & Kerala plate',
                        ),
                        trailing: const Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LearnScreen(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(LucideIcons.heartPulse, color: fit.water),
                        title: const Text('Health Connect and Apple Health'),
                        subtitle: const Text(
                          'Authorize read-only steps and weight',
                        ),
                        trailing: const Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                        ),
                        onTap: () async {
                          final ok = await SensorHealthService.instance
                              .requestHealthAuthorization();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Health permissions updated'
                                      : 'Health service unavailable or denied',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          LucideIcons.download,
                          color: fit.accentText,
                        ),
                        title: const Text('Export data (JSON)'),
                        subtitle: const Text(
                          'View or copy all local Fit One records',
                        ),
                        trailing: const Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                        ),
                        onTap: () => _showJsonExportDialog(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(LucideIcons.trash2, color: colors.error),
                        title: Text(
                          'Delete all data',
                          style: TextStyle(color: colors.error),
                        ),
                        subtitle: const Text(
                          'Clear all logs and restart onboarding',
                        ),
                        onTap: () => _confirmDeleteAll(context, ref),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.md),
                Container(
                  padding: Insets.card,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: Radii.cardBorder,
                  ),
                  child: Text(
                    'Fit One gives general wellness guidance, not medical advice. All data stays on your device.',
                    style: text.bodyMedium,
                  ),
                ),
                const SizedBox(height: Gap.lg),
                const _AppFooter(),
              ],
            ),
            const ProgressScreen(embedded: true),
            const RecompScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJsonExportDialog(BuildContext context) async {
    final jsonText = FitStorage.exportAllToJson();
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Exported Fit One data'),
        content: SizedBox(
          width: double.maxFinite,
          height: 260,
          child: SingleChildScrollView(
            child: SelectableText(jsonText, style: dlgCtx.text.bodyMedium),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonText));
              if (dlgCtx.mounted) Navigator.pop(dlgCtx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('JSON copied to clipboard')),
                );
              }
            },
            child: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
          'This removes your profile, food logs, water logs, weight history, measurements, progress photos and custom routines from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dlgCtx, true);
            },
            child: Text('Delete', style: TextStyle(color: dlgCtx.colors.error)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(userProfileProvider.notifier).deleteAllData();
    }
  }
}

/// Picture, name and the numbers that matter, shown above the Profile tabs.
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final numFmt = NumberFormat.decimalPattern();

    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xs),
      child: Row(
        children: [
          const ProfileAvatar(radius: 32, editable: true),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile.name, style: text.titleLarge),
                Text(
                  '${profile.age} yrs, ${UnitConverter.formatHeight(profile.heightCm, profile.unitSystem)}, ${UnitConverter.formatWeight(profile.weightKg, profile.unitSystem)}',
                  style: text.bodyMedium,
                ),
                Text(
                  '${numFmt.format(plan.targetCalories.round())} kcal a day',
                  style: text.labelLarge?.copyWith(color: fit.accentText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppFooter extends StatelessWidget {
  const _AppFooter();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final muted = context.colors.onSurfaceVariant;
    return Column(
      children: [
        Text(
          '${AppInfo.name} v${AppInfo.version}',
          style: text.labelLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          'Created by ${AppInfo.author}',
          style: text.titleMedium,
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          '\u00a9 ${AppInfo.year} ${AppInfo.author}. All rights reserved.',
          style: text.labelSmall?.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Exercise data: free-exercise-db. Food data: USDA FoodData Central, '
          'IFCT 2017 based estimates and Open Food Facts.',
          style: text.labelSmall?.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
