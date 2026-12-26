import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

/// One stop of the tour: which tab to show, what to spotlight (null for a
/// centred card), and what to say.
class TourStep {
  const TourStep({
    required this.title,
    required this.body,
    required this.icon,
    this.tab,
    this.target,
  });

  final String title;
  final String body;
  final IconData icon;

  /// Bottom navigation tab: 0 Today, 1 Nutrition, 2 Workouts, 3 Profile,
  /// 4 Cycle.
  final int? tab;

  /// A [TourTarget] id.
  final String? target;
}

/// Marks a widget the tour can point at.
class TourTarget extends StatelessWidget {
  const TourTarget({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: AppTour.keyFor(id), child: child);
}

/// Whether the tour starts by itself after setup. Off in widget tests.
bool appTourAutoStart =
    kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

/// The first-run tour: walks through the tabs with a spotlight on the
/// things people use most.
abstract final class AppTour {
  static final _keys = <String, GlobalKey>{};

  static GlobalKey keyFor(String id) =>
      _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'tour_$id'));

  /// Every section, in the order of the bottom bar. [cycle] adds the Cycle
  /// tab (for women with tracking on, where the tab shows).
  static List<TourStep> steps(String name, {bool cycle = false}) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    final hi = first.isEmpty || first == 'Athlete' ? '' : ', $first';
    return [
      TourStep(
        tab: 0,
        icon: LucideIcons.sparkles,
        title: 'Welcome to Fit One$hi',
        body:
            'A one minute tour of every section: Today, Nutrition, '
            '${cycle ? 'Cycle, ' : ''}Workouts and Profile.',
      ),
      const TourStep(
        tab: 0,
        target: 'today_rings',
        icon: LucideIcons.activity,
        title: 'Your day at a glance',
        body:
            'Steps, calories and water fill these rings as you go. Tap them '
            'for the details.',
      ),
      const TourStep(
        tab: 0,
        target: 'today_calories',
        icon: LucideIcons.flame,
        title: 'Calories left today',
        body:
            'What you have eaten against today\'s target. Tap it to open '
            'your food log.',
      ),
      const TourStep(
        tab: 0,
        target: 'today_water',
        icon: LucideIcons.droplet,
        title: 'Water in one tap',
        body:
            'Each tap adds a glass. Gentle reminders nudge you through the '
            'day.',
      ),
      const TourStep(
        tab: 0,
        target: 'today_summary',
        icon: LucideIcons.scale,
        title: 'Deficit or surplus',
        body:
            'Daily summary shows what you ate, what you burned and the '
            'difference, by day, week and month.',
      ),
      const TourStep(
        tab: 0,
        target: 'kai',
        icon: LucideIcons.bot,
        title: 'Meet Kai, your coach',
        body:
            'Ask anything: "calories in 2 chapati", "am I in a deficit?", '
            '"open settings". Kai answers and opens the page. Works offline.',
      ),
      const TourStep(
        tab: 0,
        target: 'quick_add',
        icon: LucideIcons.plus,
        title: 'Quick add',
        body: 'Log food, water or your weight in two taps.',
      ),
      const TourStep(
        tab: 1,
        target: 'nutrition_add',
        icon: LucideIcons.circlePlus,
        title: 'Add food',
        body:
            'Logs to the meal of the moment (breakfast 4 to 11 AM, lunch to '
            '4 PM, snack to 7 PM, then dinner). Use the arrows for another day.',
      ),
      const TourStep(
        tab: 1,
        target: 'nutrition_search',
        icon: LucideIcons.search,
        title: 'Food search',
        body:
            'Search Kerala and Indian foods (Manglish works too: "puttu", '
            '"meen curry") or scan a barcode, choose the amount and log it.',
      ),
      const TourStep(
        tab: 1,
        target: 'nutrition_diet',
        icon: LucideIcons.salad,
        title: 'Your diet',
        body:
            'Answer a few questions and get a day of meals that fits your '
            'goal, calories and food type. Log the meals in one tap.',
      ),
      const TourStep(
        tab: 1,
        target: 'nutrition_calculator',
        icon: LucideIcons.calculator,
        title: 'Calculator',
        body:
            'Your daily target, protein, carbs and fat. Change goal, pace or '
            'activity here.',
      ),
      if (cycle)
        const TourStep(
          tab: 4,
          target: 'cycle_ring',
          icon: LucideIcons.calendarHeart,
          title: 'Your cycle',
          body:
              'Your phase, the next period, a calendar to log days, and the '
              'Relief hub for period days.',
        ),
      const TourStep(
        tab: 2,
        target: 'workouts_plan',
        icon: LucideIcons.dumbbell,
        title: 'Workouts: your plan',
        body:
            'Your week, Monday to Sunday: what to train each day, or a rest '
            'day.',
      ),
      const TourStep(
        tab: 2,
        target: 'workouts_routines',
        icon: LucideIcons.clipboardList,
        title: 'Routines',
        body:
            'Make your own routine, or pick a ready-made split (push / pull / '
            'legs, upper / lower, full body).',
      ),
      const TourStep(
        tab: 2,
        target: 'workouts_start',
        icon: LucideIcons.play,
        title: 'Start a workout',
        body:
            'A guided session: warm-up, every exercise with its sets, a rest '
            'timer and demos, then stretches.',
      ),
      const TourStep(
        tab: 2,
        target: 'workouts_exercises',
        icon: LucideIcons.listChecks,
        title: 'Exercises',
        body: 'Every exercise with a demo and steps. Search by name or muscle.',
      ),
      const TourStep(
        tab: 2,
        target: 'workouts_history',
        icon: LucideIcons.history,
        title: 'History',
        body: 'Every finished workout, with your sets and personal records.',
      ),
      const TourStep(
        tab: 3,
        target: 'profile_progress',
        icon: LucideIcons.chartLine,
        title: 'Progress',
        body:
            'Your weight trend, steps, calories, training volume and records.',
      ),
      const TourStep(
        tab: 3,
        target: 'profile_recomp',
        icon: LucideIcons.ruler,
        title: 'Recomp',
        body: 'Body fat estimate, measurements and progress photos.',
      ),
      const TourStep(
        tab: 3,
        target: 'profile_settings',
        icon: LucideIcons.settings,
        title: 'Settings',
        body:
            'Goals, reminders, units, theme, food type, cycle tracking, '
            'watch and backup are all here.',
      ),
      const TourStep(
        tab: 3,
        target: 'profile_guide',
        icon: LucideIcons.bookOpen,
        title: 'Guide',
        body:
            'How every part works and what each setting does. Replay this '
            'tour from here.',
      ),
      const TourStep(
        tab: 0,
        icon: LucideIcons.partyPopper,
        title: 'You\'re all set',
        body: 'Replay this tour any time from Profile > Guide, or ask Kai.',
      ),
    ];
  }

  /// Whether the Cycle tab shows, so the tour visits it: women with cycle
  /// tracking on.
  static bool cycleShown(UserProfile profile, {required bool trackingOn}) =>
      profile.sex == BiologicalSex.female && trackingOn;

  static OverlayEntry? _entry;
  static bool get isShowing => _entry != null;

  /// Shows the tour over the app. [selectTab] switches the bottom tab.
  static void start(
    BuildContext context, {
    required String name,
    required void Function(int tab) selectTab,
    bool cycle = false,
  }) {
    if (_entry != null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _TourOverlay(
        steps: steps(name, cycle: cycle),
        selectTab: selectTab,
        onDone: () {
          entry.remove();
          _entry = null;
          selectTab(0);
          FitStorage.saveTourDone();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// After setup, once: [firstRun] is true on the first open after
  /// onboarding.
  static void maybeStart(
    BuildContext context, {
    required bool firstRun,
    required String name,
    required void Function(int tab) selectTab,
    bool cycle = false,
  }) {
    if (!appTourAutoStart || !firstRun || FitStorage.loadTourDone()) return;
    start(context, name: name, selectTab: selectTab, cycle: cycle);
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({
    required this.steps,
    required this.selectTab,
    required this.onDone,
  });

  final List<TourStep> steps;
  final void Function(int tab) selectTab;
  final VoidCallback onDone;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int _index = 0;
  Rect? _hole;
  bool _moving = true;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go(0));
  }

  @override
  void dispose() {
    // The app (or a test) tore the overlay down without finishing.
    AppTour._entry = null;
    super.dispose();
  }

  Future<void> _wait(Duration d) => MediaQuery.disableAnimationsOf(context)
      ? Future.value()
      : Future.delayed(d);

  Future<void> _go(int i) async {
    final run = ++_run;
    final step = widget.steps[i];
    setState(() {
      _index = i;
      _hole = null;
      _moving = true;
    });
    Rect? hole;
    // Whatever happens below (a tab that cannot switch, a target that is
    // gone), the card always ends up with its buttons on: the tour never
    // gets stuck.
    try {
      if (step.tab != null) widget.selectTab(step.tab!);
      // Let the tab switch and lay out.
      await _wait(const Duration(milliseconds: 320));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || run != _run) return;
      final id = step.target;
      if (id != null) {
        var ctx = AppTour.keyFor(id).currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(
            ctx,
            alignment: 0.25,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
          ).timeout(const Duration(seconds: 1), onTimeout: () {});
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || run != _run) return;
          ctx = AppTour.keyFor(id).currentContext;
          final box = ctx?.findRenderObject();
          final me = context.findRenderObject() as RenderBox?;
          if (box is RenderBox && box.hasSize && me != null) {
            final topLeft = box.localToGlobal(Offset.zero, ancestor: me);
            hole = (topLeft & box.size).inflate(6);
          }
        }
      }
    } catch (e, st) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: st, library: 'app tour'),
      );
    } finally {
      if (mounted && run == _run) {
        setState(() {
          _hole = hole;
          _moving = false;
        });
      }
    }
  }

  void _next() {
    if (_index >= widget.steps.length - 1) {
      widget.onDone();
    } else {
      _go(_index + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final step = widget.steps[_index];
    final hole = _hole;
    final reduce = MediaQuery.disableAnimationsOf(context);
    const cardMax = 420.0;
    final cardWidth = (size.width - Gap.lg * 2).clamp(0.0, cardMax);
    final left = (size.width - cardWidth) / 2;

    // Card below the spotlight when it sits in the top half, else above.
    double? top;
    double? bottom;
    if (hole == null) {
      top = null;
    } else if (hole.center.dy < size.height / 2) {
      top = (hole.bottom + Gap.sm).clamp(pad.top + Gap.sm, size.height - 260);
    } else {
      bottom = (size.height - hole.top + Gap.sm).clamp(
        pad.bottom + Gap.sm,
        size.height - pad.top - 260,
      );
    }

    final card = _TourCard(
      step: step,
      index: _index,
      count: widget.steps.length,
      onNext: _moving ? null : _next,
      onBack: _index == 0 || _moving ? null : () => _go(_index - 1),
      onSkip: widget.onDone,
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // Absorbs taps: the app waits while the tour talks.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: AnimatedSwitcher(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                // Full size: a CustomPaint without a child would be laid out
                // at zero size in the middle of the switcher.
                child: SizedBox.expand(
                  key: ValueKey(hole),
                  child: CustomPaint(
                    painter: _SpotlightPainter(
                      hole: hole,
                      scrim: colors.scrim.withValues(alpha: 0.62),
                      ring: colors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hole == null)
            Center(
              child: SizedBox(width: cardWidth, child: card),
            )
          else
            Positioned(
              left: left,
              width: cardWidth,
              top: top,
              bottom: bottom,
              child: Align(
                alignment: top != null
                    ? Alignment.topCenter
                    : Alignment.bottomCenter,
                child: card,
              ),
            ),
        ],
      ),
    );
  }
}

class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.step,
    required this.index,
    required this.count,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
  });

  final TourStep step;
  final int index;
  final int count;
  final VoidCallback? onNext;
  final VoidCallback? onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final fit = context.fit;
    final last = index == count - 1;
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Tour, step ${index + 1} of $count',
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.cardBorder,
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.sm, Gap.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(step.icon, size: 18, color: fit.accentText),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(child: Text(step.title, style: text.titleMedium)),
                  Text(
                    '${index + 1} of $count',
                    style: text.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                ],
              ),
              const SizedBox(height: Gap.xs),
              Padding(
                padding: const EdgeInsets.only(right: Gap.xs),
                child: Text(step.body, style: text.bodyMedium),
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  if (!last)
                    TextButton(
                      onPressed: onSkip,
                      child: const Text('Skip tour'),
                    ),
                  const Spacer(),
                  if (onBack != null)
                    TextButton(onPressed: onBack, child: const Text('Back')),
                  const SizedBox(width: Gap.xxs),
                  FilledButton(
                    onPressed: onNext,
                    child: Text(
                      index == 0
                          ? 'Show me'
                          : last
                          ? 'Start using Fit One'
                          : 'Next',
                    ),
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

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({
    required this.hole,
    required this.scrim,
    required this.ring,
  });

  final Rect? hole;
  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h == null) {
      canvas.drawPath(all, Paint()..color = scrim);
      return;
    }
    final rr = RRect.fromRectAndRadius(h, const Radius.circular(Radii.input));
    final cut = Path.combine(
      PathOperation.difference,
      all,
      Path()..addRRect(rr),
    );
    canvas.drawPath(cut, Paint()..color = scrim);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.hole != hole || old.scrim != scrim || old.ring != ring;
}
