import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/online_food_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

/// Searches online for [query] and returns the food the user picks (not yet
/// saved), or null if they dismiss it.
Future<FoodItem?> showOnlineFoodSearchSheet(
  BuildContext context, {
  required String query,
}) {
  return showModalBottomSheet<FoodItem>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _OnlineFoodSheet(query: query),
  );
}

/// One friendly sentence for each failed outcome.
String onlineStatusMessage(OnlineStatus status) => switch (status) {
      OnlineStatus.offline =>
        'You are offline. Online search needs an internet connection.',
      OnlineStatus.error =>
        'The food database did not respond. Try again in a moment.',
      OnlineStatus.notFound => 'Nothing found online for that search.',
      OnlineStatus.found => '',
    };

class _OnlineFoodSheet extends ConsumerStatefulWidget {
  const _OnlineFoodSheet({required this.query});

  final String query;

  @override
  ConsumerState<_OnlineFoodSheet> createState() => _OnlineFoodSheetState();
}

class _OnlineFoodSheetState extends ConsumerState<_OnlineFoodSheet> {
  late Future<OnlineLookup> _future = _run();

  Future<OnlineLookup> _run() =>
      ref.read(onlineFoodSourceProvider).search(widget.query);

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Online results', style: text.headlineMedium),
            const SizedBox(height: Gap.xxs),
            Text(
              'For "${widget.query}". Community data, so check the numbers '
              'against the pack. The food you pick is saved on this phone.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.sm),
            Expanded(
              child: FutureBuilder<OnlineLookup>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final lookup =
                      snap.data ?? const OnlineLookup(OnlineStatus.error);
                  if (lookup.status != OnlineStatus.found) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            lookup.status == OnlineStatus.offline
                                ? LucideIcons.wifiOff
                                : LucideIcons.globe,
                            size: 36,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: Gap.sm),
                          Text(
                            onlineStatusMessage(lookup.status),
                            style: text.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          if (lookup.status != OnlineStatus.notFound) ...[
                            const SizedBox(height: Gap.sm),
                            FilledButton.tonal(
                              onPressed: () {
                                final next = _run();
                                setState(() {
                                  _future = next;
                                });
                              },
                              child: const Text('Try again'),
                            ),
                          ],
                        ],
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: scroll,
                    padding: const EdgeInsets.only(bottom: Gap.xl),
                    itemCount: lookup.results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Gap.xs),
                    itemBuilder: (context, i) =>
                        _ResultTile(result: lookup.results[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.result});

  final OnlineFoodResult result;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final f = result.food;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(f),
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(f.name, style: text.titleMedium),
              const SizedBox(height: Gap.xxs),
              Text(
                '${f.servingLabel}: ${f.calories.round()} kcal, '
                'P ${f.proteinG.round()} g, C ${f.carbsG.round()} g, '
                'F ${f.fatG.round()} g',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.xxs),
              Text('${result.source}, unverified', style: text.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}
