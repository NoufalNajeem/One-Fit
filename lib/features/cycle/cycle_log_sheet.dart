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

/// Log a day: flow, symptoms, mood, energy and a note.
Future<void> showCycleLogSheet(BuildContext context, DateTime date) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CycleLogSheet(date: date),
    );

class CycleLogSheet extends ConsumerStatefulWidget {
  const CycleLogSheet({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<CycleLogSheet> createState() => _CycleLogSheetState();
}

class _CycleLogSheetState extends ConsumerState<CycleLogSheet> {
  late FlowLevel _flow;
  late Set<CycleSymptom> _symptoms;
  CycleMood? _mood;
  CycleEnergy? _energy;
  final _note = TextEditingController();

  String get _key => FitStorage.dateKey(widget.date);

  @override
  void initState() {
    super.initState();
    final old = ref.read(cycleProvider).logs[_key];
    _flow = old?.flow ?? FlowLevel.none;
    _symptoms = {...?old?.symptoms};
    _mood = old?.mood;
    _energy = old?.energy;
    _note.text = old?.note ?? '';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(cycleProvider.notifier)
        .logDay(
          CycleDailyLog(
            dateKey: _key,
            flow: _flow,
            symptoms: _symptoms,
            mood: _mood,
            energy: _energy,
            note: _note.text.trim(),
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final state = ref.watch(cycleProvider);
    final inPeriod = CycleCalculator.isLoggedPeriodDay(
      widget.date,
      state.periods,
      state.settings.periodLength,
    );
    final startsNew =
        _flow.isPeriod &&
        !inPeriod &&
        CycleCalculator.applyFlow(
              state.periods,
              widget.date,
              _flow,
              state.settings.periodLength,
            ).length >
            state.periods.length;
    final today =
        CycleCalculator.dateOnly(DateTime.now()) ==
        CycleCalculator.dateOnly(widget.date);
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: Gap.md, bottom: Gap.xs),
      child: Text(title, style: t.titleSmall),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              today
                  ? 'Log today'
                  : 'Log ${DateFormat.MMMEd().format(widget.date)}',
              style: t.headlineSmall,
            ),
            section('Flow'),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final f in FlowLevel.values)
                  ChoiceChip(
                    label: Text(f.label),
                    selected: _flow == f,
                    onSelected: (_) => setState(() => _flow = f),
                  ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  startsNew ? LucideIcons.circleAlert : LucideIcons.info,
                  size: 16,
                  color: startsNew
                      ? context.fit.accentText
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text(
                    startsNew
                        ? 'This starts a new period: today becomes Day 1.'
                        : 'Spotting does not start a new cycle. Light, medium or heavy flow on a new day starts Day 1.',
                    style: t.bodySmall?.copyWith(
                      color: startsNew
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            section('Symptoms'),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final s in CycleSymptom.values)
                  FilterChip(
                    label: Text(s.label),
                    selected: _symptoms.contains(s),
                    onSelected: (on) => setState(() {
                      on ? _symptoms.add(s) : _symptoms.remove(s);
                    }),
                  ),
              ],
            ),
            section('Mood'),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final m in CycleMood.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _mood == m,
                    onSelected: (on) => setState(() => _mood = on ? m : null),
                  ),
              ],
            ),
            section('Energy'),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                for (final e in CycleEnergy.values)
                  ChoiceChip(
                    label: Text(e.label),
                    selected: _energy == e,
                    onSelected: (on) => setState(() => _energy = on ? e : null),
                  ),
              ],
            ),
            const SizedBox(height: Gap.md),
            TextField(
              controller: _note,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(LucideIcons.notebookPen, size: 18),
              ),
            ),
            const SizedBox(height: Gap.md),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _save,
              icon: const Icon(LucideIcons.check, size: 18),
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
