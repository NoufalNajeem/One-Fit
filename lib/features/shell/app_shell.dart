import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../nutrition/nutrition_screen.dart';
import '../profile/profile_screen.dart';
import '../today/quick_add_sheet.dart';
import '../today/today_screen.dart';
import '../workouts/workouts_screen.dart';
import 'permissions_sheet.dart';

/// Asks for reminder permissions once, the first time the app opens after
/// onboarding (or after this update).
class _PermissionsOnce extends StatefulWidget {
  const _PermissionsOnce({required this.child});

  final Widget child;

  @override
  State<_PermissionsOnce> createState() => _PermissionsOnceState();
}

class _PermissionsOnceState extends State<_PermissionsOnce> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeShowPermissionsOnce(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TabDestination {
  const _TabDestination({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

const List<_TabDestination> _destinations = [
  _TabDestination(label: 'Today', icon: LucideIcons.activity),
  _TabDestination(label: 'Nutrition', icon: LucideIcons.utensils),
  _TabDestination(label: 'Workouts', icon: LucideIcons.dumbbell),
  _TabDestination(label: 'Profile', icon: LucideIcons.user),
];

/// Adaptive 4-tab application shell (Progress and Recomp live inside Profile) using [NavigationBar] on compact widths
/// and [NavigationRail] when available width exceeds 600dp.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedIndex = ref.watch(navTabProvider);
    final showQuickAdd = selectedIndex == 0 || selectedIndex == 1;

    return _PermissionsOnce(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide =
              constraints.maxWidth > AppBreakpoints.wideLayoutMinWidth;

          final page = switch (selectedIndex) {
            0 => TodayScreen(isWide: isWide),
            1 => const NutritionScreen(),
            2 => const WorkoutsScreen(),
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
                ? FloatingActionButton(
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
                  )
                : null,
            body: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: selectedIndex,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (idx) =>
                            ref.read(navTabProvider.notifier).select(idx),
                        destinations: _destinations
                            .map(
                              (d) => NavigationRailDestination(
                                icon: Icon(d.icon),
                                label: Text(d.label),
                              ),
                            )
                            .toList(),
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
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (idx) =>
                        ref.read(navTabProvider.notifier).select(idx),
                    destinations: _destinations
                        .map(
                          (d) => NavigationDestination(
                            icon: Icon(d.icon),
                            label: d.label,
                          ),
                        )
                        .toList(),
                  ),
          );
        },
      ),
    );
  }
}
