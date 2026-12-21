import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/fit_providers.dart';
import '../../core/services/online_food_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

const usdaSignupUrl = 'https://fdc.nal.usda.gov/api-key-signup';

/// Lets the person paste their own free USDA FoodData Central key. With a
/// key, online food search also covers USDA's generic foods and mixed dishes.
Future<void> showUsdaKeyDialog(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(usdaApiKeyProvider.notifier);
  final current = ref.read(usdaApiKeyProvider);
  final builtIn = notifier.isBuiltIn;
  // "Remove" only applies to a key the person typed themselves.
  final hasKey = current.isNotEmpty && !builtIn;
  // Never put the saved key back into a field: only its last characters
  // are shown, and a new key replaces it.
  final ctrl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dlg) {
      final text = dlg.text;
      return AlertDialog(
        title: const Text('USDA food database'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A free key from the US Department of Agriculture adds '
                'thousands of generic foods and mixed dishes to online search. '
                'Get one (email only, takes a minute) at:',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(usdaSignupUrl, style: text.bodySmall),
                  ),
                  IconButton(
                    tooltip: 'Copy link',
                    icon: const Icon(LucideIcons.copy, size: 18),
                    onPressed: () => Clipboard.setData(
                      const ClipboardData(text: usdaSignupUrl),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              if (builtIn) ...[
                Row(
                  children: [
                    const Icon(LucideIcons.circleCheck, size: 16),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: Text(
                        'USDA search is on, with the key built into Fit One. '
                        'Nothing to do.',
                        style: text.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
              ],
              if (hasKey) ...[
                Row(
                  children: [
                    const Icon(LucideIcons.lock, size: 16),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: Text(
                        'Key saved: ${UsdaApiKeyNotifier.masked(current)}',
                        style: text.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
              ],
              TextField(
                controller: ctrl,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: hasKey
                      ? 'Replace with a new key'
                      : builtIn
                      ? 'Your own key (optional)'
                      : 'API key',
                  hintText: 'Paste your key',
                ),
                onSubmitted: (v) =>
                    Navigator.pop(dlg, v.trim().isEmpty ? null : v.trim()),
              ),
              const SizedBox(height: Gap.xs),
              Text(
                'Stored encrypted on this phone (Android Keystore / iPhone '
                'Keychain). It is never shown in full, never exported, not '
                'backed up, and sent only to USDA over HTTPS.',
                style: text.labelSmall,
              ),
            ],
          ),
        ),
        actions: [
          if (hasKey)
            TextButton(
              onPressed: () => Navigator.pop(dlg, ''),
              child: const Text('Remove key'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: const Text('Cancel'),
          ),
          FilledButton(
            // An empty field keeps the saved key; only Remove key removes it.
            onPressed: () => Navigator.pop(
              dlg,
              ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
            ),
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
  ctrl.dispose();
  if (result == null) return;
  await notifier.set(result);
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (result.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('USDA key removed')));
    return;
  }
  messenger.showSnackBar(const SnackBar(content: Text('Checking the key…')));
  final check = await UsdaFoodSource(apiKey: result).search('rice');
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(switch (check.status) {
          OnlineStatus.found => 'Key works. Online search now includes USDA.',
          OnlineStatus.offline =>
            'Saved. You are offline, so the key could not be checked yet.',
          _ =>
            'Saved, but USDA did not accept this key. Check it and try again.',
        }),
      ),
    );
}
