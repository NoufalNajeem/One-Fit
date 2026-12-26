import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/progress_photo_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/recomp_calculator.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Shows the add-photo flow: pick an angle, then camera or gallery.
Future<void> showAddPhotoSheet(BuildContext context, {PhotoAngle? initial}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AddPhotoSheet(initialAngle: initial ?? PhotoAngle.front),
  );
}

class _AddPhotoSheet extends ConsumerStatefulWidget {
  const _AddPhotoSheet({required this.initialAngle});

  final PhotoAngle initialAngle;

  @override
  ConsumerState<_AddPhotoSheet> createState() => _AddPhotoSheetState();
}

class _AddPhotoSheetState extends ConsumerState<_AddPhotoSheet> {
  late PhotoAngle _angle = widget.initialAngle;
  bool _busy = false;

  Future<void> _add(PhotoOrigin origin) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref
        .read(progressPhotosProvider.notifier)
        .add(angle: _angle, origin: origin);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case AddPhotoResult.added:
        Haptics.light();
        Navigator.of(context).pop();
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            fitSnackBar(content: Text('${_angle.label} photo saved')),
          );
      case AddPhotoResult.cancelled:
        setState(() => _busy = false);
      case AddPhotoResult.failed:
        setState(() => _busy = false);
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            fitSnackBar(
              content: Text(
                'Could not add the photo. Check camera or photo access in Settings.',
              ),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add progress photo', style: text.headlineMedium),
          const SizedBox(height: Gap.xxs),
          Text(
            'Same spot, same light, same time of day, relaxed pose. '
            'Photos stay on this phone and are never uploaded.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: Gap.xs,
            children: [
              for (final a in PhotoAngle.values)
                ChoiceChip(
                  label: Text(a.label),
                  selected: _angle == a,
                  onSelected: (_) => setState(() => _angle = a),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _add(PhotoOrigin.camera),
              icon: const Icon(LucideIcons.sparkles, size: 18),
              label: const Text('Take photo'),
            ),
          ),
          const SizedBox(height: Gap.xs),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _add(PhotoOrigin.gallery),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('Choose from gallery'),
            ),
          ),
        ],
      ),
    );
  }
}

class ProgressPhotosScreen extends ConsumerStatefulWidget {
  const ProgressPhotosScreen({super.key});

  @override
  ConsumerState<ProgressPhotosScreen> createState() =>
      _ProgressPhotosScreenState();
}

class _ProgressPhotosScreenState extends ConsumerState<ProgressPhotosScreen> {
  PhotoAngle _angle = PhotoAngle.front;
  bool _selecting = false;
  final List<ProgressPhoto> _selected = [];

  void _toggleSelect(ProgressPhoto photo) {
    setState(() {
      if (_selected.any((p) => p.id == photo.id)) {
        _selected.removeWhere((p) => p.id == photo.id);
      } else if (_selected.length < 2) {
        _selected.add(photo);
      }
    });
    if (_selected.length == 2) {
      final pair = [..._selected]
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      setState(() {
        _selected.clear();
        _selecting = false;
      });
      _openCompare(pair.first, pair.last);
    }
  }

  void _openCompare(ProgressPhoto before, ProgressPhoto after) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoCompareScreen(before: before, after: after),
      ),
    );
  }

  void _openViewer(ProgressPhoto photo) {
    showDialog<void>(
      context: context,
      builder: (_) => _PhotoViewerDialog(photo: photo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final all = ref.watch(progressPhotosProvider);
    final photos = all
        .where((p) => p.angle == _angle)
        .toList()
        .reversed
        .toList();
    final storeReady = ref.watch(photoStoreReadyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Progress photos'),
        actions: [
          if (photos.length >= 2)
            TextButton(
              onPressed: () => setState(() {
                _selecting = !_selecting;
                _selected.clear();
              }),
              child: Text(_selecting ? 'Cancel' : 'Compare'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddPhotoSheet(context, initial: _angle),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add photo'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, 120),
          children: [
            SegmentedButton<PhotoAngle>(
              segments: [
                for (final a in PhotoAngle.values)
                  ButtonSegment(value: a, label: Text(a.label)),
              ],
              selected: {_angle},
              onSelectionChanged: (s) => setState(() {
                _angle = s.first;
                _selecting = false;
                _selected.clear();
              }),
            ),
            const SizedBox(height: Gap.sm),
            if (_selecting)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: Text(
                  'Pick two photos to compare (${_selected.length} of 2).',
                  style: text.titleMedium,
                ),
              ),
            if (photos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.xxl),
                child: Column(
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      size: 40,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: Gap.sm),
                    Text(
                      'No ${_angle.label.toLowerCase()} photos yet',
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: Gap.xxs),
                    Text(
                      'Take one now. Add another every 2 to 4 weeks to see changes the scale misses.',
                      style: text.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              storeReady.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(Gap.xl),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, _) =>
                    const Text('Photos are unavailable right now.'),
                data: (store) => GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    mainAxisSpacing: Gap.sm,
                    crossAxisSpacing: Gap.sm,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (context, i) {
                    final photo = photos[i];
                    final isSelected = _selected.any((p) => p.id == photo.id);
                    return _PhotoTile(
                      photo: photo,
                      store: store,
                      selected: isSelected,
                      onTap: () => _selecting
                          ? _toggleSelect(photo)
                          : _openViewer(photo),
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

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.photo,
    required this.store,
    required this.selected,
    required this.onTap,
  });

  final ProgressPhoto photo;
  final ProgressPhotoStore store;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final date = DateFormat.yMMMd().format(photo.recordedAt);

    return Semantics(
      button: true,
      selected: selected,
      label: '${photo.angle.label} photo from $date',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: Radii.cardBorder,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: Radii.cardBorder,
              border: Border.all(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _PhotoImage(photo: photo, store: store, cacheWidth: 420),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: colors.surface.withValues(alpha: 0.85),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.xs,
                      vertical: Gap.xxs,
                    ),
                    child: Text(date, style: text.labelSmall),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoImage extends StatelessWidget {
  const _PhotoImage({
    required this.photo,
    required this.store,
    this.cacheWidth,
    this.fit = BoxFit.cover,
  });

  final ProgressPhoto photo;
  final ProgressPhotoStore store;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Image.file(
      store.fileSync(photo.fileName),
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Container(
        color: colors.surfaceContainerHigh,
        alignment: Alignment.center,
        child: Icon(LucideIcons.x, color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _PhotoViewerDialog extends ConsumerWidget {
  const _PhotoViewerDialog({required this.photo});

  final ProgressPhoto photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final store = ref.watch(photoStoreReadyProvider).value;
    final date = DateFormat.yMMMMd().format(photo.recordedAt);

    return Dialog(
      insetPadding: const EdgeInsets.all(Gap.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(Radii.card),
              ),
              child: store == null
                  ? const SizedBox(height: 200)
                  : InteractiveViewer(
                      child: _PhotoImage(
                        photo: photo,
                        store: store,
                        fit: BoxFit.contain,
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${photo.angle.label}, $date',
                    style: text.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete photo',
                  icon: Icon(LucideIcons.trash2, color: colors.error),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete this photo?'),
                        content: const Text(
                          'It is removed from this phone and cannot be recovered.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await ref
                        .read(progressPhotosProvider.notifier)
                        .remove(photo);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Before and after, side by side, with the weight and waist closest to
/// each photo's date so the picture comes with numbers.
class PhotoCompareScreen extends ConsumerWidget {
  const PhotoCompareScreen({
    super.key,
    required this.before,
    required this.after,
  });

  final ProgressPhoto before;
  final ProgressPhoto after;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final store = ref.watch(photoStoreReadyProvider).value;
    final weights = ref.watch(weightEntriesProvider);
    final measurements = ref.watch(bodyMeasurementsProvider);
    final units = ref.watch(userProfileProvider.select((p) => p.unitSystem));
    final days = after.recordedAt.difference(before.recordedAt).inDays;

    Widget side(String title, ProgressPhoto photo) {
      final w = RecompCalculator.weightNear(weights, photo.recordedAt);
      final waist = RecompCalculator.waistNear(measurements, photo.recordedAt);
      final stats = [
        if (w != null) UnitConverter.formatWeight(w.weightKg, units),
        if (waist != null) 'waist ${waist.toStringAsFixed(1)} cm',
      ].join(', ');
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            Text(
              DateFormat.yMMMd().format(photo.recordedAt),
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.xs),
            AspectRatio(
              aspectRatio: 0.72,
              child: ClipRRect(
                borderRadius: Radii.cardBorder,
                child: store == null
                    ? const SizedBox.shrink()
                    : _PhotoImage(photo: photo, store: store),
              ),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              stats.isEmpty ? 'No measurements near this date' : stats,
              style: text.labelLarge,
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('${before.angle.label} comparison')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Gap.lg),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side('Before', before),
                const SizedBox(width: Gap.sm),
                side('After', after),
              ],
            ),
            const SizedBox(height: Gap.md),
            Text(
              days <= 0
                  ? 'Taken on the same day.'
                  : '$days ${days == 1 ? 'day' : 'days'} apart.',
              style: text.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
