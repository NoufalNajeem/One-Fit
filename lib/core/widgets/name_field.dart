import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';

/// Asks for a name in a small pop-up and returns it (trimmed), or null if the
/// person cancelled. Typing happens inside the pop-up, so no cursor is left
/// blinking on the screen behind it afterwards.
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  TextCapitalization capitalization = TextCapitalization.words,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      title: title,
      initial: initial,
      hint: hint,
      capitalization: capitalization,
    ),
  );
}

/// A name that looks like a text field but opens [showNameDialog] when tapped.
/// The text lives in [controller], so callers keep reading `controller.text`.
class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.dialogTitle,
    this.onChanged,
    this.capitalization = TextCapitalization.words,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;

  /// Pop-up title; defaults to [label].
  final String? dialogTitle;
  final ValueChanged<String>? onChanged;
  final TextCapitalization capitalization;

  Future<void> _edit(BuildContext context) async {
    final result = await showNameDialog(
      context,
      title: dialogTitle ?? label,
      initial: controller.text,
      hint: hint,
      capitalization: capitalization,
    );
    if (result == null) return;
    controller.text = result;
    onChanged?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final empty = value.text.trim().isEmpty;
        return Semantics(
          button: true,
          label: '$label, ${empty ? 'empty' : value.text}. Tap to edit',
          child: ExcludeSemantics(
            child: InkWell(
              borderRadius: Radii.inputBorder,
              onTap: () => _edit(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: InputDecorator(
                  isEmpty: empty,
                  decoration: InputDecoration(
                    labelText: label,
                    hintText: hint,
                    suffixIcon: const Icon(LucideIcons.pencil, size: 16),
                  ),
                  child: Text(
                    value.text,
                    style: text.bodyLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.capitalization,
  });

  final String title;
  final String initial;
  final String? hint;
  final TextCapitalization capitalization;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initial,
  );

  @override
  void initState() {
    super.initState();
    _ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _ctrl.text.length,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _ctrl.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        textCapitalization: widget.capitalization,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (_) => _done(),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.sm),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _done, child: const Text('Done')),
      ],
    );
  }
}
