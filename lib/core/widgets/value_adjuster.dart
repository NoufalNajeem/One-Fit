import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';

/// A number control that works three ways: drag the slider, tap − / + for
/// small steps, or tap the value and type it. All values stay in the caller's
/// internal unit; the callbacks convert to and from what the user sees.
class ValueAdjuster extends StatelessWidget {
  const ValueAdjuster({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.valueText,
    required this.onChanged,
    required this.inputText,
    required this.parseInput,
    required this.inputSuffix,
    this.decimalInput = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;

  /// Change applied by each − / + tap.
  final double step;

  /// What is shown next to the label, e.g. "70.0 kg".
  final String valueText;

  /// Text placed in the typing box, in the unit the user types in.
  final String inputText;

  /// Converts typed text to the internal unit, or null if it is not a number.
  final double? Function(String text) parseInput;
  final String inputSuffix;
  final bool decimalInput;
  final ValueChanged<double> onChanged;

  void _set(double v) => onChanged(v.clamp(min, max).toDouble());

  Future<void> _typeValue(BuildContext context) async {
    final result = await showDialog<double>(
      context: context,
      builder: (_) => _TypeValueDialog(
        label: label,
        initialText: inputText,
        suffix: inputSuffix,
        decimal: decimalInput,
        parse: parseInput,
      ),
    );
    if (result != null) _set(result);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final divisions = ((max - min) / step).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleMedium)),
            Semantics(
              button: true,
              label: '$label $valueText, tap to type a value',
              child: ExcludeSemantics(
                child: InkWell(
                  borderRadius: Radii.inputBorder,
                  onTap: () => _typeValue(context),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: Radii.inputBorder,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(valueText, style: text.titleMedium),
                        const SizedBox(width: Gap.xs),
                        Icon(
                          LucideIcons.pencil,
                          size: 14,
                          color: context.fit.accentText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Decrease $label',
              onPressed: value <= min ? null : () => _set(value - step),
              icon: const Icon(LucideIcons.minus, size: 18),
            ),
            Expanded(
              child: Slider(
                value: value.clamp(min, max).toDouble(),
                min: min,
                max: max,
                divisions: divisions > 0 ? divisions : null,
                onChanged: onChanged,
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Increase $label',
              onPressed: value >= max ? null : () => _set(value + step),
              icon: const Icon(LucideIcons.plus, size: 18),
            ),
          ],
        ),
      ],
    );
  }
}

/// Owns its text controller so it is disposed only after the dialog has fully
/// left the screen.
class _TypeValueDialog extends StatefulWidget {
  const _TypeValueDialog({
    required this.label,
    required this.initialText,
    required this.suffix,
    required this.decimal,
    required this.parse,
  });

  final String label;
  final String initialText;
  final String suffix;
  final bool decimal;
  final double? Function(String text) parse;

  @override
  State<_TypeValueDialog> createState() => _TypeValueDialogState();
}

class _TypeValueDialogState extends State<_TypeValueDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = widget.parse(_controller.text);
    if (parsed == null) {
      setState(() => _error = 'Enter a number');
    } else {
      Navigator.pop(context, parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            widget.decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
          ),
        ],
        decoration: InputDecoration(
          suffixText: widget.suffix,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Set')),
      ],
    );
  }
}
