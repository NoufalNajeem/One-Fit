import 'package:material_ui/material_ui.dart';

import '../models/fitness_models.dart';
import '../theme/app_spacing.dart';

/// A row of body-part chips ("All", Chest, Back, Legs...) that scrolls sideways.
/// Used wherever an exercise is chosen, next to a search box.
class MuscleFilterChips extends StatelessWidget {
  const MuscleFilterChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final MuscleGroup? selected;
  final ValueChanged<MuscleGroup?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: Gap.xs),
            child: ChoiceChip(
              label: const Text('All parts'),
              selected: selected == null,
              onSelected: (_) => onChanged(null),
            ),
          ),
          for (final m in MuscleGroup.values)
            Padding(
              padding: const EdgeInsets.only(right: Gap.xs),
              child: ChoiceChip(
                label: Text(m.label),
                selected: selected == m,
                onSelected: (_) => onChanged(selected == m ? null : m),
              ),
            ),
        ],
      ),
    );
  }
}
