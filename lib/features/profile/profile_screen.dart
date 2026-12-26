import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/tab_request_listener.dart';
import '../../core/models/diet_models.dart';
import '../nutrition/food_type_dialog.dart';
import '../../core/utils/coach_hello.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/cloud_provider.dart';
import '../../core/services/cloud_config.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/app_info.dart';
import '../../core/widgets/profile_avatar.dart';
import 'edit_profile_screen.dart';
import 'water_reminder_sheet.dart';
import '../../core/utils/water_reminders.dart';
import '../recomp/recomp_screen.dart';
import '../progress/progress_screen.dart';
import 'guide_tab.dart';
import 'settings_cards.dart';
import '../../core/utils/haptics.dart';
import '../coach/coach_sheet.dart';
import '../../core/widgets/undo_snack_bar.dart';
import '../tour/app_tour.dart';

/// Opens the screen where name, body details, activity and goal can change.
Future<void> openEditProfile(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()));

/// Moves [h] one more step in [direction] when it lands on [other], so the dark
/// and light hours are never the same, and wraps around midnight.
int _otherHour(int h, int other, int direction) {
  var v = (h % 24 + 24) % 24;
  if (v == other) v = ((v + (direction >= 0 ? 1 : -1)) % 24 + 24) % 24;
  return v;
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;

    final profile = ref.watch(userProfileProvider);

    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final signedIn = ref.watch(cloudProvider.select((c) => c.signedIn));
    final schedule = ref.watch(themeScheduleProvider);

    Future<void> updateProfile(UserProfile next) async {
      await ref.read(userProfileProvider.notifier).updateProfile(next);
    }

    return DefaultTabController(
      length: 4,
      child: TabRequestListener(
        tab: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Profile'),
            actions: const [
              CoachButton(page: CoachPage.profile),
              SizedBox(width: Gap.sm),
            ],
          ),
          body: Column(
            children: [
              const _ProfileHeader(),
              const TabBar(
                tabs: [
                  TourTarget(
                    id: 'profile_progress',
                    child: Tab(text: 'Progress'),
                  ),
                  TourTarget(
                    id: 'profile_recomp',
                    child: Tab(text: 'Recomp'),
                  ),
                  TourTarget(
                    id: 'profile_settings',
                    child: Tab(text: 'Settings'),
                  ),
                  TourTarget(
                    id: 'profile_guide',
                    child: Tab(text: 'Guide'),
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    const ProgressScreen(embedded: true),
                    const RecompScreen(),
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
                                Text(
                                  'Display and units',
                                  style: text.titleMedium,
                                ),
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
                                  subtitle: schedule.enabled
                                      ? const Text(
                                          'Set by the time of day below',
                                        )
                                      : null,
                                  value: isDark,
                                  onChanged: schedule.enabled
                                      ? null
                                      : (v) => ref
                                            .read(themeModeProvider.notifier)
                                            .setDarkMode(v),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  secondary: Icon(
                                    LucideIcons.clock,
                                    color: fit.accentText,
                                  ),
                                  title: const Text('Switch by time of day'),
                                  subtitle: Text(
                                    schedule.enabled
                                        ? 'Dark from ${WaterReminders.formatHour(schedule.darkFromHour)}, light from ${WaterReminders.formatHour(schedule.lightFromHour)}'
                                        : 'Dark at night, light in the day',
                                  ),
                                  value: schedule.enabled,
                                  onChanged: (v) => ref
                                      .read(themeScheduleProvider.notifier)
                                      .set(schedule.copyWith(enabled: v)),
                                ),
                                if (schedule.enabled) ...[
                                  HourStepper(
                                    label: 'Dark from',
                                    hour: schedule.darkFromHour,
                                    color: fit.accentText,
                                    canDecrease: true,
                                    canIncrease: true,
                                    onChanged: (h) => ref
                                        .read(themeScheduleProvider.notifier)
                                        .set(
                                          schedule.copyWith(
                                            darkFromHour: _otherHour(
                                              h,
                                              schedule.lightFromHour,
                                              h - schedule.darkFromHour,
                                            ),
                                          ),
                                        ),
                                  ),
                                  const SizedBox(height: Gap.xs),
                                  HourStepper(
                                    label: 'Light from',
                                    hour: schedule.lightFromHour,
                                    color: fit.accentText,
                                    canDecrease: true,
                                    canIncrease: true,
                                    onChanged: (h) => ref
                                        .read(themeScheduleProvider.notifier)
                                        .set(
                                          schedule.copyWith(
                                            lightFromHour: _otherHour(
                                              h,
                                              schedule.darkFromHour,
                                              h - schedule.lightFromHour,
                                            ),
                                          ),
                                        ),
                                  ),
                                ],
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
                                const SizedBox(height: Gap.md),
                                // Food search and Kai follow this.
                                Text('Food type', style: text.labelSmall),
                                const SizedBox(height: Gap.xs),
                                Wrap(
                                  spacing: Gap.xs,
                                  runSpacing: Gap.xs,
                                  children: [
                                    for (final p in const [
                                      DietPattern.veg,
                                      DietPattern.egg,
                                      DietPattern.nonveg,
                                      DietPattern.vegan,
                                    ])
                                      ChoiceChip(
                                        avatar: Icon(foodTypeIcon(p), size: 16),
                                        label: Text(foodTypeShort(p)),
                                        selected: profile.eats == p,
                                        onSelected: (_) => updateProfile(
                                          profile.copyWith(foodPattern: p),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: Gap.md),
                        const AccountSettingsCard(),
                        if (CloudConfig.isConfigured)
                          const SizedBox(height: Gap.md),
                        const GoalsSettingsCard(),
                        const SizedBox(height: Gap.md),
                        const RemindersSettingsCard(),
                        const SizedBox(height: Gap.md),
                        const ConnectionsSettingsCard(),
                        const SizedBox(height: Gap.md),
                        const CycleSettingsCard(),
                        const SizedBox(height: Gap.md),
                        Card(
                          child: Column(
                            children: [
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
                                leading: Icon(
                                  LucideIcons.trash2,
                                  color: colors.error,
                                ),
                                title: Text(
                                  'Delete all data',
                                  style: TextStyle(color: colors.error),
                                ),
                                subtitle: Text(
                                  signedIn
                                      ? 'Clears this phone and your cloud backup, then restarts setup'
                                      : 'Clear all logs and restart onboarding',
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
                            signedIn
                                ? 'Fit One gives general wellness guidance, not medical advice. Your data is on this phone and backed up privately to your account.'
                                : 'Fit One gives general wellness guidance, not medical advice. All data stays on this phone.',
                            style: text.bodyMedium,
                          ),
                        ),
                        const SizedBox(height: Gap.lg),
                        const _AppFooter(),
                      ],
                    ),
                    const GuideTab(),
                  ],
                ),
              ),
            ],
          ),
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
                  fitSnackBar(content: Text('JSON copied to clipboard')),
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
    final signedIn = ref.read(cloudProvider).signedIn;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Delete all data?'),
        content: Text(
          signedIn
              ? 'This removes your profile, food logs, water logs, weight history, measurements, progress photos and custom routines from this device and from your cloud backup. You stay signed in.'
              : 'This removes your profile, food logs, water logs, weight history, measurements, progress photos and custom routines from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Haptics.heavy();
              Navigator.pop(dlgCtx, true);
            },
            child: Text('Delete', style: TextStyle(color: dlgCtx.colors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final cloud = ref.read(cloudProvider.notifier);
    if (signedIn) {
      try {
        await cloud.deleteCloudData();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            fitSnackBar(
              content: const Text(
                'Could not reach the cloud. Connect to the internet and try again.',
              ),
            ),
          );
        }
        cloud.resumeWatching();
        return;
      }
    }
    await ref.read(userProfileProvider.notifier).deleteAllData();
    if (signedIn) cloud.resumeWatching();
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
          IconButton(
            tooltip: 'Edit your details',
            icon: const Icon(LucideIcons.pencil),
            onPressed: () => openEditProfile(context),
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
        Text('Created by ${AppInfo.author}', style: text.titleMedium),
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
