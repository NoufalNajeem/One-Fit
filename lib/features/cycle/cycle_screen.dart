import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/cycle_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/cycle_calculator.dart';
import 'cycle_log_sheet.dart';
import 'cycle_ring.dart';
import 'cycle_setup_sheet.dart';
import '../../core/utils/coach_hello.dart';
import '../coach/coach_sheet.dart';
import '../tour/app_tour.dart';
import 'relief_hub_screen.dart';

Future<void> showCycleScreen(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const CycleScreen()));

/// The menstrual cycle tracker: as a page (from Settings, Kai or a
/// reminder) or as the Cycle tab ([asTab]: no back arrow, Kai beside the
/// settings button).
class CycleScreen extends ConsumerStatefulWidget {
  const CycleScreen({super.key, this.asTab = false});

  final bool asTab;

  @override
  ConsumerState<CycleScreen> createState() => _CycleScreenState();
}

class _CycleScreenState extends ConsumerState<CycleScreen> {
  bool _month = false;
  late DateTime _monthShown = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final state = ref.watch(cycleProvider);
    final status = ref.watch(cycleStatusProvider);
    final relief = ref.watch(cycleReliefProvider).value;
    final now = DateTime.now();
    final today = CycleCalculator.dateOnly(now);
    final todayKey = FitStorage.dateKey(today);
    final todayLog = state.logs[todayKey];

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.asTab,
        title: const Text('Menstrual cycle'),
        actions: [
          IconButton(
            tooltip: 'Cycle settings',
            onPressed: () => showCycleSetupSheet(context),
            icon: const Icon(LucideIcons.slidersHorizontal),
          ),
          if (widget.asTab) ...[
            const CoachButton(page: CoachPage.cycle),
            const SizedBox(width: Gap.sm),
          ],
        ],
      ),
      floatingActionButton: status == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showCycleLogSheet(context, today),
              icon: const Icon(LucideIcons.plus),
              label: const Text('Log today'),
            ),
      body: status == null
          ? _SetupPrompt(onSetUp: () => showCycleSetupSheet(context))
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xs,
                Gap.lg,
                Gap.huge + Gap.xl,
              ),
              children: [
                Center(
                  child: TourTarget(
                    id: 'cycle_ring',
                    child: CycleRing(status: status),
                  ),
                ),
                const SizedBox(height: Gap.sm),
                Center(
                  child: Text(
                    CycleCalculator.headline(status, today),
                    style: t.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: Gap.xxs),
                Center(
                  child: Text(
                    status.windowDays > 0
                        ? 'Expected around ${DateFormat.MMMd().format(CycleCalculator.addDays(status.nextStart, -status.windowDays))}'
                              ' to ${DateFormat.MMMd().format(CycleCalculator.addDays(status.nextStart, status.windowDays))}'
                        : 'Next period ${DateFormat.MMMEd().format(status.nextStart)}'
                              '${state.settings.notifyBefore && status.alertDate.isAfter(today) ? '  ·  reminder ${DateFormat.MMMd().format(status.alertDate)}' : ''}',
                    style: t.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (_askStarted(status, state, today, todayKey)) ...[
                  const SizedBox(height: Gap.md),
                  _StartedPrompt(
                    onYes: () =>
                        ref.read(cycleProvider.notifier).startPeriod(today),
                    onNotYet: () =>
                        ref.read(cycleProvider.notifier).notYet(today),
                  ),
                ],
                if (status.onPeriod) ...[
                  const SizedBox(height: Gap.sm),
                  Center(
                    child: TextButton.icon(
                      onPressed: () =>
                          ref.read(cycleProvider.notifier).endPeriod(today),
                      icon: const Icon(LucideIcons.circleCheck, size: 18),
                      label: const Text('My period ended today'),
                    ),
                  ),
                ],
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _month
                            ? DateFormat.yMMMM().format(_monthShown)
                            : 'This week',
                        style: t.titleMedium,
                      ),
                    ),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Week')),
                        ButtonSegment(value: true, label: Text('Month')),
                      ],
                      selected: {_month},
                      onSelectionChanged: (v) =>
                          setState(() => _month = v.first),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                _Calendar(
                  month: _month ? _monthShown : null,
                  status: status,
                  state: state,
                  today: today,
                  onMonth: (m) => setState(() => _monthShown = m),
                ),
                const SizedBox(height: Gap.xs),
                const _Legend(),
                const SizedBox(height: Gap.md),
                if (relief != null) ...[
                  _TodayCard(
                    guide: relief.guideFor(status.phase),
                    phase: status.phase,
                    log: todayLog,
                  ),
                  const SizedBox(height: Gap.sm),
                ],
                Card(
                  color: fit.accentText.withValues(alpha: 0.08),
                  child: ListTile(
                    contentPadding: Insets.card,
                    leading: Icon(
                      LucideIcons.heartHandshake,
                      color: fit.accentText,
                    ),
                    title: const Text('Pain relief hub'),
                    subtitle: const Text(
                      'Comfort foods, gentle guided moves and tips',
                    ),
                    trailing: const Icon(LucideIcons.chevronRight, size: 18),
                    onTap: () => showReliefHub(context),
                  ),
                ),
                const SizedBox(height: Gap.md),
                _History(state: state),
                if (CycleCalculator.worthAskingDoctor(
                  status,
                  state.periods,
                )) ...[
                  const SizedBox(height: Gap.sm),
                  Card(
                    color: colors.errorContainer,
                    child: Padding(
                      padding: Insets.card,
                      child: Text(
                        'Your recent cycles are outside the usual range or very late. It is worth talking to a doctor.',
                        style: t.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ],
                if (relief != null) ...[
                  const SizedBox(height: Gap.sm),
                  CycleDisclaimer(relief: relief),
                ],
              ],
            ),
    );
  }

  /// "Has your period started?" when it is due or late and not answered
  /// today.
  bool _askStarted(
    CycleStatus s,
    CycleState state,
    DateTime today,
    String key,
  ) {
    if (s.onPeriod || state.settings.notYetDate == key) return false;
    final until = s.daysUntil(today);
    return until <= 0 || (s.windowDays > 0 && until <= s.windowDays);
  }
}

class _SetupPrompt extends StatelessWidget {
  const _SetupPrompt({required this.onSetUp});

  final VoidCallback onSetUp;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    return ListView(
      padding: const EdgeInsets.all(Gap.xl),
      children: [
        const SizedBox(height: Gap.xl),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: fit.accentText.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.calendarHeart,
              size: 32,
              color: fit.accentText,
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text(
          'Track your cycle',
          style: t.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Know where you are in your cycle, get training tips that fit, and a heads-up before your period. Private to you.',
          style: t.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Gap.lg),
        TourTarget(
          id: 'cycle_ring',
          child: FilledButton(
            onPressed: onSetUp,
            child: const Text('Set up in 30 seconds'),
          ),
        ),
      ],
    );
  }
}

class _StartedPrompt extends StatelessWidget {
  const _StartedPrompt({required this.onYes, required this.onNotYet});

  final VoidCallback onYes;
  final VoidCallback onNotYet;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    return Card(
      color: colors.errorContainer.withValues(alpha: 0.6),
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Has your period started?', style: t.titleSmall),
            const SizedBox(height: Gap.xxs),
            Text(
              'Fit One never starts a new cycle on its own. Tell it when it begins.',
              style: t.bodySmall,
            ),
            const SizedBox(height: Gap.xs),
            Row(
              children: [
                FilledButton(
                  onPressed: onYes,
                  child: const Text('Yes, it started today'),
                ),
                const SizedBox(width: Gap.xs),
                TextButton(onPressed: onNotYet, child: const Text('Not yet')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.month,
    required this.status,
    required this.state,
    required this.today,
    required this.onMonth,
  });

  /// Null: the week around today.
  final DateTime? month;
  final CycleStatus status;
  final CycleState state;
  final DateTime today;
  final ValueChanged<DateTime> onMonth;

  @override
  Widget build(BuildContext context) {
    final predicted = CycleCalculator.predictedDays(status);
    final t = context.text;
    Widget cell(DateTime d, {bool inMonth = true}) {
      final logged = CycleCalculator.isLoggedPeriodDay(
        d,
        state.periods,
        state.settings.periodLength,
      );
      return _DayCell(
        date: d,
        logged: logged,
        predicted: !logged && predicted.contains(d),
        isToday: d == today,
        hasLog: state.logs.containsKey(FitStorage.dateKey(d)),
        faded: !inMonth,
        future: d.isAfter(today),
      );
    }

    final m = month;
    if (m == null) {
      final days = [
        for (var i = -3; i <= 3; i++) CycleCalculator.addDays(today, i),
      ];
      return Row(children: [for (final d in days) Expanded(child: cell(d))]);
    }
    final first = DateTime(m.year, m.month);
    final lead = first.weekday - 1;
    final start = CycleCalculator.addDays(first, -lead);
    final daysInMonth = DateTime(m.year, m.month + 1, 0).day;
    final rows = ((lead + daysInMonth) / 7).ceil();
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => onMonth(DateTime(m.year, m.month - 1)),
              icon: const Icon(LucideIcons.chevronLeft),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => onMonth(DateTime(m.year, m.month + 1)),
              icon: const Icon(LucideIcons.chevronRight),
            ),
          ],
        ),
        Row(
          children: [
            for (final w in const [
              'Mon',
              'Tue',
              'Wed',
              'Thu',
              'Fri',
              'Sat',
              'Sun',
            ])
              Expanded(
                child: Center(child: Text(w, style: t.labelSmall)),
              ),
          ],
        ),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: () {
                    final d = CycleCalculator.addDays(start, r * 7 + c);
                    return cell(d, inMonth: d.month == m.month);
                  }(),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.logged,
    required this.predicted,
    required this.isToday,
    required this.hasLog,
    required this.faded,
    required this.future,
  });

  final DateTime date;
  final bool logged;
  final bool predicted;
  final bool isToday;
  final bool hasLog;
  final bool faded;
  final bool future;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final red = colors.error;
    final label = [
      DateFormat.MMMEd().format(date),
      if (logged) 'period day',
      if (predicted) 'predicted period',
      if (isToday) 'today',
      if (hasLog) 'has a log',
    ].join(', ');
    return Semantics(
      button: !future,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: future ? null : () => showCycleLogSheet(context, date),
        child: Opacity(
          opacity: faded ? 0.4 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormat.E().format(date).substring(0, 1),
                  style: t.labelSmall,
                ),
                const SizedBox(height: 2),
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: logged ? red : null,
                    border: predicted
                        ? Border.all(color: red, width: 2)
                        : isToday
                        ? Border.all(color: colors.onSurface, width: 2)
                        : null,
                  ),
                  child: Text(
                    '${date.day}',
                    style: t.labelLarge?.copyWith(
                      color: logged ? colors.onError : colors.onSurface,
                      fontWeight: isToday ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasLog ? context.fit.accentText : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    Widget item(Widget dot, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: Gap.xxs),
        Text(text, style: t.labelSmall),
      ],
    );
    return Wrap(
      spacing: Gap.md,
      runSpacing: Gap.xxs,
      children: [
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: colors.error,
              shape: BoxShape.circle,
            ),
          ),
          'Period',
        ),
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.error, width: 2),
            ),
          ),
          'Predicted',
        ),
        item(
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: context.fit.accentText,
              shape: BoxShape.circle,
            ),
          ),
          'Logged symptoms',
        ),
        Text(
          'Tap a day to log it',
          style: t.labelSmall?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.guide,
    required this.phase,
    required this.log,
  });

  final CyclePhaseGuide guide;
  final CyclePhase phase;
  final CycleDailyLog? log;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final color = phaseColor(context, phase);
    Widget row(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.labelLarge),
                Text(text, style: t.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: Gap.xs),
                Text('${phase.label} phase', style: t.titleMedium),
              ],
            ),
            const SizedBox(height: Gap.xxs),
            Text(
              guide.summary,
              style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            if (log != null &&
                (log!.symptoms.isNotEmpty ||
                    log!.mood != null ||
                    log!.energy != null))
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs),
                child: Text(
                  'Today: ${[...log!.symptoms.map((s) => s.label.toLowerCase()), if (log!.mood != null) log!.mood!.label.toLowerCase(), if (log!.energy != null) log!.energy!.label.toLowerCase()].join(', ')}',
                  style: t.labelMedium,
                ),
              ),
            row(
              LucideIcons.dumbbell,
              'Training',
              adaptiveTrainingTip(guide, log),
            ),
            row(LucideIcons.utensils, 'Food', guide.nutrition),
          ],
        ),
      ),
    );
  }
}

class _History extends ConsumerWidget {
  const _History({required this.state});

  final CycleState state;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    CyclePeriodRange? p,
  ) async {
    final now = DateTime.now();
    final s = p?.start ?? CycleCalculator.addDays(now, -30);
    final e =
        p?.end ?? CycleCalculator.addDays(s, state.settings.periodLength - 1);
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: DateTimeRange(start: s, end: e.isAfter(now) ? now : e),
      helpText: p == null ? 'Add a past period' : 'Edit period dates',
    );
    if (range == null) return;
    final n = ref.read(cycleProvider.notifier);
    if (p == null) {
      await n.addPeriod(range.start, range.end);
    } else {
      await n.updatePeriod(
        p,
        CyclePeriodRange(start: range.start, end: range.end),
      );
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    CyclePeriodRange p,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this period?'),
        content: Text(
          '${DateFormat.MMMd().format(p.start)} will be removed from your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(cycleProvider.notifier).deletePeriod(p);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.text;
    final colors = context.colors;
    final periods = state.periods.reversed.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Period history', style: t.titleMedium)),
            TextButton.icon(
              onPressed: () => _edit(context, ref, null),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add past period'),
            ),
          ],
        ),
        for (final (i, p) in periods.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: Gap.xs),
            child: ListTile(
              leading: Icon(LucideIcons.droplet, color: colors.error),
              title: Text(
                p.end == null
                    ? '${DateFormat.MMMd().format(p.start)}, ongoing'
                    : '${DateFormat.MMMd().format(p.start)} to ${DateFormat.MMMd().format(p.end!)}',
              ),
              subtitle: Text(
                [
                  if (p.end != null)
                    '${CycleCalculator.days(p.start, p.end!) + 1} days',
                  if (i + 1 < periods.length)
                    'cycle ${CycleCalculator.days(periods[i + 1].start, p.start)} days',
                ].join('  ·  '),
              ),
              trailing: PopupMenuButton<String>(
                tooltip: 'Edit or delete',
                onSelected: (v) => v == 'edit'
                    ? _edit(context, ref, p)
                    : _delete(context, ref, p),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit dates')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
