import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/custom_split.dart';
import '../../core/utils/workout_analytics.dart';

/// Opens the custom split builder: a focus for each day of the week.
Future<bool?> showCustomSplitPage(BuildContext context) =>
    Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const CustomSplitPage()));

class CustomSplitPage extends ConsumerStatefulWidget {
  const CustomSplitPage({super.key});

  @override
  ConsumerState<CustomSplitPage> createState() => _CustomSplitPageState();
}

class _CustomSplitPageState extends ConsumerState<CustomSplitPage> {
  late List<CustomSplitDay> _days;
  late Map<int, String> _previous;
  final _names = <int, TextEditingController>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final week = ref.read(weeklyDayPlansProvider);
    _days = CustomSplit.fromWeek(week);
    _previous = {for (final d in _days) d.weekday: d.label};
    for (final d in _days) {
      _names[d.weekday] = TextEditingController(text: d.name);
    }
  }

  @override
  void dispose() {
    for (final c in _names.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(int weekday, SplitFocus focus) => setState(() {
    _days[weekday - 1] = _days[weekday - 1].copyWith(focus: focus);
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    final days = [
      for (final d in _days) d.copyWith(name: _names[d.weekday]!.text),
    ];
    final split = CustomSplit.build(days, previousLabels: _previous);
    await ref.read(routinesProvider.notifier).applySplitTemplate(split);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Custom split')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.lg),
        children: [
          Text(CustomSplit.summary(_days), style: t.titleMedium),
          const SizedBox(height: Gap.xxs),
          Text(
            'Pick what each day trains. Starter exercises are filled in; tap '
            'a day in your plan later to change them.',
            style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: Gap.md),
          for (final d in _days) ...[
            _DayCard(
              day: d,
              nameController: _names[d.weekday]!,
              onFocus: (f) => _set(d.weekday, f),
              onNameChanged: () => setState(() {}),
            ),
            const SizedBox(height: Gap.sm),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.sm),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: _saving ? null : _save,
            icon: const Icon(LucideIcons.check, size: 20),
            label: const Text('Save split'),
          ),
        ),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.nameController,
    required this.onFocus,
    required this.onNameChanged,
  });

  final CustomSplitDay day;
  final TextEditingController nameController;
  final ValueChanged<SplitFocus> onFocus;
  final VoidCallback onNameChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final rest = day.focus == SplitFocus.rest;
    final count = day.focus == SplitFocus.custom
        ? day.existing.length
        : CustomSplit.exercisesFor(day.focus).length;
    final detail = rest
        ? 'Rest day'
        : count == 0
        ? 'Add exercises later'
        : '$count exercises';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, 0, Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: Gap.md),
              child: Row(
                children: [
                  Icon(
                    rest ? LucideIcons.moon : LucideIcons.dumbbell,
                    size: 18,
                    color: rest ? colors.onSurfaceVariant : fit.accentText,
                  ),
                  const SizedBox(width: Gap.xs),
                  Expanded(
                    child: Text(
                      WorkoutAnalytics.weekdayNames[day.weekday - 1],
                      style: t.titleMedium,
                    ),
                  ),
                  Text(
                    detail,
                    style: t.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.xs),
            // One swipeable line of choices.
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: Gap.md),
                itemCount: SplitFocus.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
                itemBuilder: (_, i) {
                  final f = SplitFocus.values[i];
                  return ChoiceChip(
                    label: Text(f.label),
                    selected: day.focus == f,
                    onSelected: (_) => onFocus(f),
                  );
                },
              ),
            ),
            if (day.focus == SplitFocus.custom)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, Gap.sm, Gap.md, 0),
                child: TextField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => onNameChanged(),
                  decoration: const InputDecoration(
                    labelText: 'Day name',
                    hintText: 'For example Glutes and abs',
                    prefixIcon: Icon(LucideIcons.pencil, size: 18),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
