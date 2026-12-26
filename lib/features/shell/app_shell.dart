import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../cycle/cycle_screen.dart';
import '../nutrition/nutrition_screen.dart';
import '../profile/profile_screen.dart';
import '../today/quick_add_sheet.dart';
import '../today/today_screen.dart';
import '../workouts/active_workout_bar.dart';
import '../workouts/workouts_screen.dart';
import '../tour/app_tour.dart';
import 'permissions_sheet.dart';

/// Asks for reminder permissions once, the first time the app opens after
/// onboarding (or after this update).
class _PermissionsOnce extends ConsumerStatefulWidget {
  const _PermissionsOnce({required this.child});

  final Widget child;

  @override
  ConsumerState<_PermissionsOnce> createState() => _PermissionsOnceState();
}

class _PermissionsOnceState extends ConsumerState<_PermissionsOnce> {
  @override
  void initState() {
    super.initState();
    // A tapped cycle reminder opens the cycle screen.
    NotificationService.cycleTapped.addListener(_openCycle);
    // First open after setup: reminders sheet, then the app tour.
    final firstRun = !FitStorage.loadPermissionsPrompted();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Women who set up the app before tracking came on by default get it
      // switched on once, so the Cycle tab shows for them too.
      await ref
          .read(cycleProvider.notifier)
          .autoEnableForWomenOnce(ref.read(userProfileProvider));
      if (!mounted) return;
      _openCycle();
      await maybeShowPermissionsOnce(context);
      if (!mounted) return;
      final profile = ref.read(userProfileProvider);
      AppTour.maybeStart(
        context,
        firstRun: firstRun,
        name: profile.name,
        selectTab: ref.read(navTabProvider.notifier).select,
        cycle: AppTour.cycleShown(
          profile,
          trackingOn: ref.read(cycleProvider).settings.enabled,
        ),
      );
    });
  }

  void _openCycle() {
    if (!mounted || !NotificationService.cycleTapped.value) return;
    NotificationService.cycleTapped.value = false;
    showCycleScreen(context);
  }

  @override
  void dispose() {
    NotificationService.cycleTapped.removeListener(_openCycle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TabDestination {
  const _TabDestination({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Tab ids, as kept in [navTabProvider]. The ids never change; only which
/// tabs show (and in what order) does.
abstract final class AppTab {
  static const today = 0;
  static const nutrition = 1;
  static const workouts = 2;
  static const profile = 3;
  static const cycle = 4;

  /// The tabs in the bar, in order: Cycle sits after Nutrition, and only
  /// for women who have cycle tracking on. Pure, so tested.
  static List<int> visible({required bool showCycle}) => [
    today,
    nutrition,
    if (showCycle) cycle,
    workouts,
    profile,
  ];
}

const Map<int, _TabDestination> _destinations = {
  AppTab.today: _TabDestination(label: 'Today', icon: LucideIcons.activity),
  AppTab.nutrition: _TabDestination(
    label: 'Nutrition',
    icon: LucideIcons.utensils,
  ),
  AppTab.cycle: _TabDestination(
    label: 'Cycle',
    icon: LucideIcons.calendarHeart,
  ),
  AppTab.workouts: _TabDestination(
    label: 'Workouts',
    icon: LucideIcons.dumbbell,
  ),
  AppTab.profile: _TabDestination(label: 'Profile', icon: LucideIcons.user),
};

/// Adaptive application shell (Progress and Recomp live inside Profile)
/// using [NavigationBar] on compact widths and [NavigationRail] when the
/// width exceeds 600dp. Women with cycle tracking on get a Cycle tab.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showCycle =
        ref.watch(userProfileProvider.select((p) => p.sex)) ==
            BiologicalSex.female &&
        ref.watch(cycleProvider.select((c) => c.settings.enabled));
    final tabs = AppTab.visible(showCycle: showCycle);
    final picked = ref.watch(navTabProvider);
    // A hidden tab (Cycle after tracking was turned off) falls back to Today.
    final selectedIndex = tabs.contains(picked) ? picked : AppTab.today;
    final position = tabs.indexOf(selectedIndex);
    void select(int pos) => ref.read(navTabProvider.notifier).select(tabs[pos]);
    final showQuickAdd =
        selectedIndex == AppTab.today || selectedIndex == AppTab.nutrition;

    return _PermissionsOnce(
      child: WorkoutLifecycleWatcher(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide =
                constraints.maxWidth > AppBreakpoints.wideLayoutMinWidth;

            final page = switch (selectedIndex) {
              AppTab.today => TodayScreen(isWide: isWide),
              AppTab.nutrition => const NutritionScreen(),
              AppTab.workouts => const WorkoutsScreen(),
              AppTab.cycle => const CycleScreen(asTab: true),
              _ => const ProfileScreen(),
            };

            final body = SafeArea(
              top: selectedIndex == 0,
              bottom: false,
              child: AnimatedSwitcher(
                duration: motionDuration(context, Motion.short),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: KeyedSubtree(
                  key: ValueKey<int>(selectedIndex),
                  child: page,
                ),
              ),
            );

            return Scaffold(
              floatingActionButton: showQuickAdd
                  ? TourTarget(
                      id: 'quick_add',
                      child: FloatingActionButton(
                        tooltip: 'Quick add',
                        shape: const CircleBorder(),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          useSafeArea: true,
                          isScrollControlled: true,
                          showDragHandle: true,
                          builder: (_) => const QuickAddSheet(),
                        ),
                        child: const Icon(LucideIcons.plus),
                      ),
                    )
                  : null,
              body: isWide
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: position,
                          labelType: NavigationRailLabelType.all,
                          onDestinationSelected: select,
                          destinations: [
                            for (final id in tabs)
                              NavigationRailDestination(
                                icon: Icon(_destinations[id]!.icon),
                                label: Text(_destinations[id]!.label),
                              ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: AppBreakpoints.maxContentWidth,
                              ),
                              child: body,
                            ),
                          ),
                        ),
                      ],
                    )
                  : body,
              // A running workout sits just above the tabs on every page.
              bottomNavigationBar: isWide
                  ? const SafeArea(top: false, child: ActiveWorkoutBar())
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ActiveWorkoutBar(),
                        NavigationBar(
                          selectedIndex: position,
                          onDestinationSelected: select,
                          destinations: [
                            for (final id in tabs)
                              NavigationDestination(
                                icon: Icon(_destinations[id]!.icon),
                                label: _destinations[id]!.label,
                              ),
                          ],
                        ),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}
