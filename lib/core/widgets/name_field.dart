import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';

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

/// An inline name box. Typing happens right here (no pop-up). Pressing Done
/// on the keyboard or tapping anywhere else closes the keyboard and the
/// cursor, so nothing is left blinking. The text lives in [controller].
class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.dialogTitle,
    this.onChanged,
    this.capitalization = TextCapitalization.words,
    this.focusNode,
    this.onSave,
  });

  final FocusNode? focusNode;

  /// When set, a tick button on the left of the box saves the name.
  final VoidCallback? onSave;

  final TextEditingController controller;
  final String label;
  final String? hint;

  /// Kept for older callers; not shown any more.
  final String? dialogTitle;
  final ValueChanged<String>? onChanged;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textCapitalization: capitalization,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: onSave == null
            ? null
            : IconButton(
                tooltip: 'Save name',
                onPressed: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  onSave!();
                },
                icon: const Icon(LucideIcons.circleCheck),
              ),
      ),
      onChanged: onChanged,
      onSubmitted: (_) {
        FocusManager.instance.primaryFocus?.unfocus();
        onSave?.call();
      },
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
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
