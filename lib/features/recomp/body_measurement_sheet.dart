import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/recomp_calculator.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

Future<void> showBodyMeasurementSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const BodyMeasurementSheet(),
  );
}

/// Logs tape measurements (cm). Only the waist is required; neck and hip
/// unlock the body-fat estimate. Values left blank keep their last value.
class BodyMeasurementSheet extends ConsumerStatefulWidget {
  const BodyMeasurementSheet({super.key});

  @override
  ConsumerState<BodyMeasurementSheet> createState() =>
      _BodyMeasurementSheetState();
}

class _Field {
  _Field(this.label, this.hint, this.min, this.max, {this.required = false});

  final String label;
  final String hint;
  final double min;
  final double max;
  final bool required;
  final TextEditingController controller = TextEditingController();
  String? error;
}

class _BodyMeasurementSheetState extends ConsumerState<BodyMeasurementSheet> {
  late final _Field waist = _Field(
    'Waist',
    'Around the navel, relaxed, after breathing out',
    40,
    200,
    required: true,
  );
  late final _Field neck = _Field(
    'Neck',
    'Just below the Adam\'s apple',
    20,
    70,
  );
  late final _Field hip = _Field('Hip', 'Widest part of the hips', 50, 200);
  late final _Field chest = _Field('Chest', 'Across the nipple line', 50, 200);
  late final _Field arm = _Field(
    'Upper arm',
    'Flexed, midpoint of the biceps',
    15,
    70,
  );
  late final _Field thigh = _Field(
    'Thigh',
    'Midway between hip and knee',
    30,
    110,
  );

  List<_Field> get _all => [waist, neck, hip, chest, arm, thigh];

  @override
  void initState() {
    super.initState();
    final latest = RecompCalculator.latestMerged(
      ref.read(bodyMeasurementsProvider),
    );
    void fill(_Field f, double? v) {
      if (v != null) f.controller.text = v.toStringAsFixed(1);
    }

    fill(waist, latest?.waistCm);
    fill(neck, latest?.neckCm);
    fill(hip, latest?.hipCm);
    fill(chest, latest?.chestCm);
    fill(arm, latest?.armCm);
    fill(thigh, latest?.thighCm);
  }

  @override
  void dispose() {
    for (final f in _all) {
      f.controller.dispose();
    }
    super.dispose();
  }

  double? _parse(_Field f) =>
      double.tryParse(f.controller.text.trim().replaceAll(',', '.'));

  bool _validate() {
    var ok = true;
    setState(() {
      for (final f in _all) {
        final raw = f.controller.text.trim();
        final v = _parse(f);
        if (raw.isEmpty) {
          f.error = f.required ? 'Enter your waist' : null;
          if (f.required) ok = false;
        } else if (v == null || v < f.min || v > f.max) {
          f.error = 'Enter ${f.min.round()}-${f.max.round()} cm';
          ok = false;
        } else {
          f.error = null;
        }
      }
    });
    return ok;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    Haptics.light();
    await ref
        .read(bodyMeasurementsProvider.notifier)
        .save(
          waistCm: _parse(waist),
          neckCm: _parse(neck),
          hipCm: _parse(hip),
          chestCm: _parse(chest),
          armCm: _parse(arm),
          thighCm: _parse(thigh),
        );
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(fitSnackBar(content: Text('Measurements saved')));
  }

  Widget _input(_Field f) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: TextField(
        controller: f.controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: f.required ? '${f.label} (required)' : f.label,
          helperText: f.hint,
          helperMaxLines: 2,
          suffixText: 'cm',
          errorText: f.error,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final sex = ref.watch(userProfileProvider.select((p) => p.sex));
    final needsHip = sex != BiologicalSex.male;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Log measurements', style: text.headlineMedium),
            const SizedBox(height: Gap.xxs),
            Text(
              'Measure in the morning with a soft tape, once a week. '
              'Leave a field empty to keep its last value.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.md),
            _input(waist),
            _input(neck),
            if (needsHip) _input(hip),
            Text(
              needsHip
                  ? 'Neck and hip together give a body-fat estimate.'
                  : 'Neck gives a body-fat estimate.',
              style: text.labelSmall,
            ),
            const SizedBox(height: Gap.md),
            Text('Optional', style: text.titleMedium),
            const SizedBox(height: Gap.xs),
            _input(chest),
            _input(arm),
            _input(thigh),
            const SizedBox(height: Gap.sm),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: _save,
                child: const Text('Save measurements'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
