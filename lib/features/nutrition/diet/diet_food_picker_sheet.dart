import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/diet_models.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/diet_planner.dart';
import 'diet_texts.dart';

enum _Group {
  all('All'),
  protein('Protein'),
  carbs('Carbs'),
  veg('Vegetables'),
  fruit('Fruit'),
  dairy('Dairy'),
  fat('Nuts and fats'),
  snack('Snacks'),
  occasional('Occasionally');

  const _Group(this.label);
  final String label;

  bool matches(DietFood f) {
    final occasional = f.entry.limit || f.role == DietRole.treat;
    return switch (this) {
      _Group.all => true,
      _Group.protein => f.role == DietRole.protein && !occasional,
      _Group.carbs => f.role == DietRole.carb && !occasional,
      _Group.veg => f.role == DietRole.veg,
      _Group.fruit => f.role == DietRole.fruit,
      _Group.dairy => f.role == DietRole.dairy,
      _Group.fat => f.role == DietRole.fat,
      _Group.snack => f.role == DietRole.snack && !occasional,
      _Group.occasional => occasional,
    };
  }
}

/// Lets the user choose a food to add to, or swap into, a meal.
/// Returns the chosen food, or null if dismissed.
Future<DietFood?> showDietFoodPicker(
  BuildContext context, {
  required List<DietFood> catalog,
  required DietPreferences prefs,
  required DietSlot slot,
  DietRole? startRole,
  List<DietFood> recommended = const [],
  String? recommendedTitle,
}) {
  return showModalBottomSheet<DietFood>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _PickerSheet(
        catalog: catalog,
        prefs: prefs,
        slot: slot,
        startRole: startRole,
        recommended: recommended,
        recommendedTitle: recommendedTitle,
      ),
    ),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({
    required this.catalog,
    required this.prefs,
    required this.slot,
    required this.startRole,
    required this.recommended,
    required this.recommendedTitle,
  });

  final List<DietFood> catalog;
  final DietPreferences prefs;
  final DietSlot slot;
  final DietRole? startRole;
  final List<DietFood> recommended;
  final String? recommendedTitle;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late _Group _group = switch (widget.startRole) {
    DietRole.protein => _Group.protein,
    DietRole.carb => _Group.carbs,
    DietRole.veg => _Group.veg,
    DietRole.fruit => _Group.fruit,
    DietRole.dairy => _Group.dairy,
    DietRole.fat => _Group.fat,
    DietRole.snack => _Group.snack,
    _ => _Group.all,
  };
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final all = DietPlanner.options(
      catalog: widget.catalog,
      prefs: widget.prefs,
    );
    final q = _query.trim().toLowerCase();
    final items =
        all
            .where(
              (f) =>
                  _group.matches(f) &&
                  (q.isEmpty || f.food.name.toLowerCase().contains(q)),
            )
            .toList()
          ..sort((a, b) {
            // Foods that suit this meal come first.
            final fa = a.entry.meals.contains(widget.slot.mealType) ? 0 : 1;
            final fb = b.entry.meals.contains(widget.slot.mealType) ? 0 : 1;
            if (fa != fb) return fa.compareTo(fb);
            if (a.entry.common != b.entry.common) {
              return a.entry.common ? -1 : 1;
            }
            return a.food.name.compareTo(b.food.name);
          });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose a food for ${widget.slot.label.toLowerCase()}',
              style: text.titleLarge,
            ),
            const SizedBox(height: Gap.xs),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search foods',
                prefixIcon: Icon(LucideIcons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: Gap.xs),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final g in _Group.values)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: ChoiceChip(
                        label: Text(g.label),
                        selected: _group == g,
                        onSelected: (_) => setState(() => _group = g),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.recommended.isNotEmpty &&
                q.isEmpty &&
                _group == _Group.all) ...[
              const SizedBox(height: Gap.xs),
              Text(
                widget.recommendedTitle ?? 'Good fits',
                style: text.titleMedium,
              ),
              const SizedBox(height: Gap.xxs),
              for (final f in widget.recommended)
                _row(context, f, highlight: true),
              const Divider(height: Gap.lg),
            ],
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'No matching foods.',
                        style: text.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.only(bottom: Gap.xl),
                      itemCount: items.length,
                      itemBuilder: (context, i) => _row(context, items[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, DietFood f, {bool highlight = false}) {
    final text = context.text;
    final fd = f.food;
    final occasional = f.entry.limit || f.role == DietRole.treat;
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.xs),
      color: highlight ? context.fit.accentText.withValues(alpha: 0.08) : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(f),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.md,
            vertical: Gap.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fd.name, style: text.titleMedium),
              Text(
                '${DietTexts.portion(fd, 1)}: ${fd.calories.round()} kcal, '
                'P ${fd.proteinG.round()} g, C ${fd.carbsG.round()} g, F ${fd.fatG.round()} g',
                style: text.bodyMedium,
              ),
              if (occasional) Text('Occasional food', style: text.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}
