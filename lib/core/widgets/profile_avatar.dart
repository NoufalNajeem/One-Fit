import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/fit_providers.dart';
import '../services/progress_photo_service.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/haptics.dart';
import 'undo_snack_bar.dart';

/// Round profile picture. Shows the saved photo, or the first letter of the
/// name. When [editable], tapping it offers camera, gallery or remove.
class ProfileAvatar extends ConsumerWidget {
  const ProfileAvatar({super.key, this.radius = 28, this.editable = false});

  final double radius;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final profile = ref.watch(userProfileProvider);
    final store = ref.watch(avatarStoreReadyProvider).value;
    final candidate = (store != null && profile.avatarFileName != null)
        ? store.fileSync(profile.avatarFileName!)
        : null;
    // Not on this phone yet (restoring from the cloud): show the initial
    // until the download lands, then the picture.
    final file = candidate != null && candidate.existsSync() ? candidate : null;

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: colors.primary.withValues(alpha: 0.16),
      foregroundImage: file != null ? FileImage(file) : null,
      onForegroundImageError: file != null ? (_, _) {} : null,
      child: Text(
        profile.name.isEmpty ? 'F' : profile.name[0].toUpperCase(),
        style: context.text.headlineMedium?.copyWith(
          color: context.fit.accentText,
        ),
      ),
    );

    if (!editable) return avatar;

    return Semantics(
      button: true,
      label: 'Profile picture. Tap to change.',
      child: ExcludeSemantics(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => showAvatarSheet(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.surface, width: 2),
                  ),
                  child: Icon(
                    LucideIcons.pencil,
                    size: 12,
                    color: colors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showAvatarSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _AvatarSheet(),
  );
}

class _AvatarSheet extends ConsumerWidget {
  const _AvatarSheet();

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    PhotoOrigin origin,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final result = await ref
        .read(userProfileProvider.notifier)
        .changeAvatar(origin);
    switch (result) {
      case AddPhotoResult.added:
        Haptics.light();
        navigator.pop();
        messenger
          ..clearSnackBars()
          ..showSnackBar(fitSnackBar(content: Text('Profile picture updated')));
      case AddPhotoResult.cancelled:
        break;
      case AddPhotoResult.failed:
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            fitSnackBar(
              content: Text(
                'Could not use that photo. Check camera or photo access in Settings.',
              ),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPhoto =
        ref.watch(userProfileProvider.select((p) => p.avatarFileName)) != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Profile picture', style: context.text.headlineMedium),
            const SizedBox(height: Gap.sm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.sparkles),
              title: const Text('Take a photo'),
              onTap: () => _pick(context, ref, PhotoOrigin.camera),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.plus),
              title: const Text('Choose from gallery'),
              onTap: () => _pick(context, ref, PhotoOrigin.gallery),
            ),
            if (hasPhoto)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.trash2, color: context.colors.error),
                title: const Text('Remove photo'),
                onTap: () async {
                  final navigator = Navigator.of(context);
                  await ref.read(userProfileProvider.notifier).removeAvatar();
                  navigator.pop();
                },
              ),
          ],
        ),
      ),
    );
  }
}
