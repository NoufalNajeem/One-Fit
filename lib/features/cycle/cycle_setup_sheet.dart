import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/cycle_models.dart';
import '../../core/providers/cycle_provider.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/cycle_reminders.dart';

/// Quick setup (or edit): last period start, cycle and period length,
/// irregular cycles, reminders and discreet text. Returns true when saved.
Future<bool?> showCycleSetupSheet(BuildContext context) =>
    showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const CycleSetupSheet(),
    );

class CycleSetupSheet extends ConsumerStatefulWidget {
  const CycleSetupSheet({super.key});

  @override
  ConsumerState<CycleSetupSheet> createState() => _CycleSetupSheetState();
}

class _CycleSetupSheetState extends ConsumerState<CycleSetupSheet> {
  late DateTime _lastStart;
  late double _cycle;
  late double _period;
  late bool _irregular;
  late bool _before;
  late bool _expected;
  late bool _discreet;
  late int _days;
  late String _discreetTitle;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = ref.read(cycleProvider);
    final now = DateTime.now();
    _lastStart = s.periods.isEmpty
        ? DateTime(now.year, now.month, now.day - 7)
        : s.periods.last.start;
    _cycle = s.settings.cycleLength.toDouble();
    _period = s.settings.periodLength.toDouble();
    _irregular = s.settings.irregular;
    _before = s.settings.notifyBefore;
    _expected = s.settings.notifyExpected;
    _discreet = s.settings.discreet;
    _days = s.settings.daysBefore;
    _discreetTitle = s.settings.discreetTitle;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _lastStart.isAfter(now) ? now : _lastStart,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: now,
      helpText: 'First day of your last period',
    );
    if (picked != null) setState(() => _lastStart = picked);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref
        .read(cycleProvider.notifier)
        .completeSetup(
          lastStart: _lastStart,
          cycleLength: _cycle.round(),
          periodLength: _period.round(),
          irregular: _irregular,
          notifyBefore: _before,
          notifyExpected: _expected,
          discreet: _discreet,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final muted = t.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cycle tracking', style: t.headlineSmall),
            const SizedBox(height: Gap.xxs),
            Text(
              'Phase-aware training tips, comfort ideas and reminders. Stays on this phone.',
              style: muted,
            ),
            const SizedBox(height: Gap.md),
            Card(
              child: ListTile(
                leading: Icon(LucideIcons.calendarDays, color: fit.accentText),
                title: const Text('Last period started'),
                subtitle: Text(DateFormat.yMMMEd().format(_lastStart)),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _pickDate,
              ),
            ),
            const SizedBox(height: Gap.sm),
            _SliderRow(
              label: 'Cycle length',
              value: _cycle,
              min: CycleSettings.minCycle.toDouble(),
              max: CycleSettings.maxCycle.toDouble(),
              unit: 'days',
              onChanged: (v) => setState(() => _cycle = v),
            ),
            Text(
              'Most cycles are 21 to 35 days. Start to start, day 1 is the first day of bleeding.',
              style: muted,
            ),
            const SizedBox(height: Gap.sm),
            _SliderRow(
              label: 'Period length',
              value: _period,
              min: CycleSettings.minPeriod.toDouble(),
              max: CycleSettings.maxPeriod.toDouble(),
              unit: 'days',
              onChanged: (v) => setState(() => _period = v),
            ),
            const SizedBox(height: Gap.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('My cycles are irregular'),
              subtitle: const Text(
                'For PCOS or varying lengths: predicts from your recent cycles and shows a window, not one day',
              ),
              value: _irregular,
              onChanged: (v) => setState(() => _irregular = v),
            ),
            const Divider(),
            Text('Reminders at 9 AM', style: t.titleSmall),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('$_days ${_days == 1 ? 'day' : 'days'} before'),
              value: _before,
              onChanged: (v) => setState(() => _before = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('On the expected day'),
              value: _expected,
              onChanged: (v) => setState(() => _expected = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Discreet notifications'),
              subtitle: Text(
                _discreet
                    ? 'Lock screen shows only "$_discreetTitle"'
                    : 'Lock screen says "${CycleReminders.beforeTitle(_days)}"',
              ),
              value: _discreet,
              onChanged: (v) => setState(() => _discreet = v),
            ),
            const SizedBox(height: Gap.sm),
            Text(
              'Wellness guidance only: not a medical diagnosis and not a method of contraception.',
              style: muted,
            ),
            const SizedBox(height: Gap.md),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _saving ? null : _save,
              icon: const Icon(LucideIcons.check, size: 18),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String unit;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: t.titleSmall)),
            Text(
              '${value.round()} $unit',
              style: t.titleSmall?.copyWith(
                color: context.fit.accentText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: (max - min).round(),
          label: '${value.round()}',
          onChanged: onChanged,
        ),
      ],
    );
  }
}
