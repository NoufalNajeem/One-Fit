import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/ble_provider.dart';
import '../../core/services/ble_sensor_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';

Future<void> showConnectedDevicesSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const ConnectedDevicesSheet(),
  );
}

/// Pair a Bluetooth heart rate monitor or smart scale that uses the standard
/// Bluetooth profiles. Watches that only sync to their own app are read
/// through Health Connect / Apple Health instead.
class ConnectedDevicesSheet extends ConsumerWidget {
  const ConnectedDevicesSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xl),
        children: [
          Text('Connected devices', style: text.headlineMedium),
          const SizedBox(height: Gap.xs),
          Text(
            'Connect straight to a Bluetooth heart rate strap or band, or a '
            'smart scale, while Fit One is open.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: Gap.md),
          const _DeviceSection(kind: BleDeviceKind.heartRate),
          const SizedBox(height: Gap.md),
          const _DeviceSection(kind: BleDeviceKind.scale),
          const SizedBox(height: Gap.md),
          Container(
            padding: Insets.card,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: Radii.cardBorder,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.info, size: 18, color: colors.primary),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: Text(
                        'Which devices work here?',
                        style: text.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Here: devices that use the standard Bluetooth Heart Rate '
                  'or Weight Scale profile, such as chest straps (Polar, '
                  'Garmin HRM, Coospo), arm bands, and many smart scales. '
                  'Bands like Mi Band or Amazfit work here only with "heart '
                  'rate broadcast" turned on in their own app.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'Everything else (Galaxy Watch, Fitbit, Apple Watch, most '
                  'bands): keep using its own app and let it save to Health '
                  'Connect or Apple Health. Fit One then reads steps, sleep, '
                  'heart rate and distance from there.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceSection extends ConsumerWidget {
  const _DeviceSection({required this.kind});

  final BleDeviceKind kind;

  bool get _isHr => kind == BleDeviceKind.heartRate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final state = ref.watch(bleDevicesProvider);
    final link = state.link(kind);
    final notifier = ref.read(bleDevicesProvider.notifier);
    final busy =
        link.status == BleLinkStatus.scanning ||
        link.status == BleLinkStatus.connecting;
    final accent = _isHr ? colors.error : fit.accentText;

    String status;
    switch (link.status) {
      case BleLinkStatus.connected:
        status = _isHr
            ? (state.bpm != null
                  ? 'Connected · ${state.bpm} bpm'
                  : 'Connected · waiting for a reading')
            : (state.weight != null
                  ? 'Connected · ${state.weight!.weightKg.toStringAsFixed(1)} kg'
                  : 'Connected · step on the scale');
      case BleLinkStatus.connecting:
        status = 'Connecting to ${link.deviceName ?? 'device'}…';
      case BleLinkStatus.scanning:
        status = 'Looking for devices…';
      case BleLinkStatus.failed:
      case BleLinkStatus.idle:
        status = link.savedName != null
            ? 'Last used: ${link.savedName}'
            : 'Not connected';
    }

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: accent.withValues(alpha: 0.14),
                  foregroundColor: accent,
                  child: Icon(
                    _isHr ? LucideIcons.heartPulse : LucideIcons.scale,
                    size: 20,
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isHr ? 'Heart rate monitor' : 'Smart scale',
                        style: text.titleMedium,
                      ),
                      Text(status, style: text.bodyMedium),
                    ],
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (link.message != null) ...[
              const SizedBox(height: Gap.xs),
              Text(
                link.message!,
                style: text.bodyMedium?.copyWith(
                  color: link.status == BleLinkStatus.failed
                      ? colors.error
                      : null,
                ),
              ),
            ],
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                if (link.isConnected)
                  FilledButton.tonalIcon(
                    onPressed: () => notifier.disconnect(kind),
                    icon: const Icon(LucideIcons.bluetoothOff, size: 18),
                    label: const Text('Disconnect'),
                  )
                else ...[
                  if (link.status == BleLinkStatus.scanning)
                    FilledButton.tonalIcon(
                      onPressed: () => notifier.stopScan(kind),
                      icon: const Icon(LucideIcons.x, size: 18),
                      label: const Text('Stop'),
                    )
                  else
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : () => notifier.scan(kind),
                      icon: const Icon(
                        LucideIcons.bluetoothSearching,
                        size: 18,
                      ),
                      label: const Text('Scan'),
                    ),
                  if (link.savedId != null)
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => notifier.reconnect(kind),
                      icon: const Icon(LucideIcons.refreshCw, size: 18),
                      label: Text('Reconnect ${link.savedName ?? ''}'.trim()),
                    ),
                ],
                if (link.savedId != null && !busy)
                  TextButton(
                    onPressed: () => notifier.forget(kind),
                    child: const Text('Forget'),
                  ),
              ],
            ),
            if (!link.isConnected && link.found.isNotEmpty) ...[
              const SizedBox(height: Gap.xs),
              const Divider(height: Gap.sm),
              for (final d in link.found)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.bluetooth),
                  title: Text(d.name),
                  subtitle: d.rssi == null
                      ? null
                      : Text(_signal(d.rssi!), style: text.labelSmall),
                  trailing: TextButton(
                    onPressed: busy && link.status != BleLinkStatus.scanning
                        ? null
                        : () => notifier.connect(kind, d.id, d.name),
                    child: const Text('Connect'),
                  ),
                ),
            ],
            if (_isHr) ...[
              const SizedBox(height: Gap.xs),
              Text(
                'Connected during a workout, your live heart rate and zone '
                'show in the workout screen, and the average and peak are '
                'saved with it.',
                style: text.labelSmall,
              ),
            ] else ...[
              const SizedBox(height: Gap.xs),
              Text(
                'Step on the scale while connected; the reading appears in '
                'Log weight for one-tap saving.',
                style: text.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _signal(int rssi) {
    if (rssi >= -60) return 'Strong signal';
    if (rssi >= -80) return 'Good signal';
    return 'Weak signal, move closer';
  }
}
