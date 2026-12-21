import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/ble_sensor_service.dart';
import '../storage/fit_storage.dart';
import '../utils/ble_parsers.dart';

/// Which Bluetooth implementation to use. Tests and desktop override this;
/// on a phone it is flutter_blue_plus.
final bleGatewayProvider = Provider<BleGateway>((ref) {
  final phone =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  // Widget tests report android/iOS too, but have no Bluetooth plugin; the
  // real gateway guards every call, so it fails quietly there.
  return phone ? FlutterBluePlusGateway() : const UnavailableBleGateway();
});

/// Settings switch for Bluetooth devices. Off disconnects everything and
/// hides the live heart rate and scale reading.
class BluetoothEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => FitStorage.loadBluetoothEnabled();

  Future<void> set(bool on) async {
    state = on;
    await FitStorage.saveBluetoothEnabled(on);
    if (!on) {
      final ble = ref.read(bleDevicesProvider.notifier);
      for (final kind in BleDeviceKind.values) {
        await ble.stopScan(kind);
        await ble.disconnect(kind);
      }
      ble.clearWeight();
    }
  }
}

final bluetoothEnabledProvider =
    NotifierProvider<BluetoothEnabledNotifier, bool>(
      BluetoothEnabledNotifier.new,
    );

enum BleLinkStatus { idle, scanning, connecting, connected, failed }

/// State of one device kind (heart rate monitor or scale).
@immutable
class BleLinkState {
  const BleLinkState({
    this.status = BleLinkStatus.idle,
    this.found = const [],
    this.deviceId,
    this.deviceName,
    this.savedId,
    this.savedName,
    this.message,
  });

  final BleLinkStatus status;
  final List<BleFoundDevice> found;

  /// The connected (or connecting) device.
  final String? deviceId;
  final String? deviceName;

  /// The last paired device, for one-tap reconnect.
  final String? savedId;
  final String? savedName;

  /// A short, plain explanation after a failure.
  final String? message;

  bool get isConnected => status == BleLinkStatus.connected;

  BleLinkState copyWith({
    BleLinkStatus? status,
    List<BleFoundDevice>? found,
    String? deviceId,
    String? deviceName,
    String? savedId,
    String? savedName,
    String? message,
    bool clearDevice = false,
    bool clearMessage = false,
    bool clearSaved = false,
  }) => BleLinkState(
    status: status ?? this.status,
    found: found ?? this.found,
    deviceId: clearDevice ? null : (deviceId ?? this.deviceId),
    deviceName: clearDevice ? null : (deviceName ?? this.deviceName),
    savedId: clearSaved ? null : (savedId ?? this.savedId),
    savedName: clearSaved ? null : (savedName ?? this.savedName),
    message: clearMessage ? null : (message ?? this.message),
  );
}

@immutable
class BleDevicesState {
  const BleDevicesState({
    this.heartRate = const BleLinkState(),
    this.scale = const BleLinkState(),
    this.bpm,
    this.bpmAt,
    this.weight,
    this.weightAt,
  });

  final BleLinkState heartRate;
  final BleLinkState scale;

  /// Latest heart rate from the connected monitor (null when none).
  final int? bpm;
  final DateTime? bpmAt;

  /// Latest reading from the connected scale (null until one arrives).
  final WeightReading? weight;
  final DateTime? weightAt;

  BleLinkState link(BleDeviceKind kind) =>
      kind == BleDeviceKind.heartRate ? heartRate : scale;

  BleDevicesState withLink(BleDeviceKind kind, BleLinkState link) =>
      kind == BleDeviceKind.heartRate
      ? BleDevicesState(
          heartRate: link,
          scale: scale,
          bpm: link.isConnected ? bpm : null,
          bpmAt: link.isConnected ? bpmAt : null,
          weight: weight,
          weightAt: weightAt,
        )
      : BleDevicesState(
          heartRate: heartRate,
          scale: link,
          bpm: bpm,
          bpmAt: bpmAt,
          weight: weight,
          weightAt: weightAt,
        );

  BleDevicesState withBpm(int bpm, DateTime at) => BleDevicesState(
    heartRate: heartRate,
    scale: scale,
    bpm: bpm,
    bpmAt: at,
    weight: weight,
    weightAt: weightAt,
  );

  BleDevicesState withWeight(WeightReading? w, DateTime? at) => BleDevicesState(
    heartRate: heartRate,
    scale: scale,
    bpm: bpm,
    bpmAt: bpmAt,
    weight: w,
    weightAt: at,
  );
}

/// Scans for, connects to and reads standard Bluetooth heart rate monitors
/// (service 0x180D) and weight scales (service 0x181D).
class BleDevicesNotifier extends Notifier<BleDevicesState> {
  final Map<BleDeviceKind, StreamSubscription<List<BleFoundDevice>>> _scans =
      {};
  final Map<BleDeviceKind, StreamSubscription<List<int>>> _data = {};

  BleGateway get _gateway => ref.read(bleGatewayProvider);

  @override
  BleDevicesState build() {
    ref.onDispose(() {
      for (final s in _scans.values) {
        s.cancel();
      }
      for (final s in _data.values) {
        s.cancel();
      }
      _scans.clear();
      _data.clear();
    });
    BleLinkState saved(BleDeviceKind kind) {
      final d = FitStorage.loadBleDevice(kind.storageKey);
      return BleLinkState(savedId: d?.$1, savedName: d?.$2);
    }

    return BleDevicesState(
      heartRate: saved(BleDeviceKind.heartRate),
      scale: saved(BleDeviceKind.scale),
    );
  }

  void _setLink(BleDeviceKind kind, BleLinkState link) {
    state = state.withLink(kind, link);
  }

  /// Looks for devices for [timeout]. Returns false when Bluetooth or its
  /// permission is not available (with a message in the state).
  Future<bool> scan(
    BleDeviceKind kind, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    await stopScan(kind);
    if (!ref.read(bluetoothEnabledProvider)) {
      _setLink(
        kind,
        state
            .link(kind)
            .copyWith(
              status: BleLinkStatus.failed,
              message: 'Bluetooth devices are turned off in Settings.',
            ),
      );
      return false;
    }
    if (!await _gateway.isAvailable()) {
      _setLink(
        kind,
        state
            .link(kind)
            .copyWith(
              status: BleLinkStatus.failed,
              message: 'Bluetooth is not available on this device.',
            ),
      );
      return false;
    }
    if (!await _gateway.requestPermissions()) {
      _setLink(
        kind,
        state
            .link(kind)
            .copyWith(
              status: BleLinkStatus.failed,
              message: 'Allow Nearby devices (Bluetooth) to find it.',
            ),
      );
      return false;
    }
    _setLink(
      kind,
      state
          .link(kind)
          .copyWith(
            status: BleLinkStatus.scanning,
            found: const [],
            clearMessage: true,
          ),
    );
    _scans[kind] = _gateway
        .scan(kind, timeout: timeout)
        .listen(
          (found) {
            if (state.link(kind).status != BleLinkStatus.scanning) return;
            _setLink(kind, state.link(kind).copyWith(found: found));
          },
          onDone: () => _endScan(kind),
          onError: (_) => _endScan(kind),
          cancelOnError: true,
        );
    return true;
  }

  void _endScan(BleDeviceKind kind) {
    _scans.remove(kind);
    final link = state.link(kind);
    if (link.status != BleLinkStatus.scanning) return;
    _setLink(
      kind,
      link.copyWith(
        status: BleLinkStatus.idle,
        message: link.found.isEmpty
            ? 'Nothing found. Wake the device and keep it close, then scan again.'
            : null,
      ),
    );
  }

  Future<void> stopScan(BleDeviceKind kind) async {
    final sub = _scans.remove(kind);
    if (sub == null) return;
    await sub.cancel();
    await _gateway.stopScan();
    final link = state.link(kind);
    if (link.status == BleLinkStatus.scanning) {
      _setLink(kind, link.copyWith(status: BleLinkStatus.idle));
    }
  }

  /// Connects to [id] and starts reading. Remembers it for next time.
  Future<bool> connect(
    BleDeviceKind kind,
    String id,
    String name, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (!ref.read(bluetoothEnabledProvider)) return false;
    await stopScan(kind);
    await _data.remove(kind)?.cancel();
    _setLink(
      kind,
      state
          .link(kind)
          .copyWith(
            status: BleLinkStatus.connecting,
            deviceId: id,
            deviceName: name,
            clearMessage: true,
          ),
    );
    try {
      final stream = await _gateway
          .connect(kind, id, timeout: timeout)
          .timeout(timeout + const Duration(seconds: 5));
      _data[kind] = stream.listen(
        (bytes) => _onData(kind, bytes),
        onDone: () => _onLost(kind),
        onError: (_) => _onLost(kind),
      );
      await FitStorage.saveBleDevice(kind.storageKey, id, name);
      _setLink(
        kind,
        state
            .link(kind)
            .copyWith(
              status: BleLinkStatus.connected,
              savedId: id,
              savedName: name,
            ),
      );
      return true;
    } catch (_) {
      _setLink(
        kind,
        state
            .link(kind)
            .copyWith(
              status: BleLinkStatus.failed,
              clearDevice: true,
              message:
                  'Could not connect. Make sure it is on, close by, and not '
                  'connected to another app.',
            ),
      );
      return false;
    }
  }

  /// Reconnects to the device paired last time.
  Future<bool> reconnect(BleDeviceKind kind) async {
    final link = state.link(kind);
    if (link.savedId == null || !ref.read(bluetoothEnabledProvider)) {
      return false;
    }
    if (!await _gateway.requestPermissions()) {
      _setLink(
        kind,
        link.copyWith(
          status: BleLinkStatus.failed,
          message: 'Allow Nearby devices (Bluetooth) to connect.',
        ),
      );
      return false;
    }
    return connect(kind, link.savedId!, link.savedName ?? 'Device');
  }

  void _onData(BleDeviceKind kind, List<int> bytes) {
    final now = DateTime.now();
    if (kind == BleDeviceKind.heartRate) {
      final r = parseHeartRateMeasurement(bytes);
      // A strap that reports no skin contact sends junk values.
      if (r == null || r.sensorContact == false) return;
      state = state.withBpm(r.bpm, now);
    } else {
      final w = parseWeightMeasurement(bytes);
      if (w == null) return;
      state = state.withWeight(w, now);
    }
  }

  void _onLost(BleDeviceKind kind) {
    _data.remove(kind);
    final link = state.link(kind);
    if (link.status != BleLinkStatus.connected) return;
    _setLink(
      kind,
      link.copyWith(
        status: BleLinkStatus.idle,
        clearDevice: true,
        message: 'Disconnected.',
      ),
    );
  }

  Future<void> disconnect(BleDeviceKind kind) async {
    await _data.remove(kind)?.cancel();
    await _gateway.disconnect(kind);
    _setLink(
      kind,
      state
          .link(kind)
          .copyWith(
            status: BleLinkStatus.idle,
            clearDevice: true,
            clearMessage: true,
          ),
    );
  }

  /// Forgets the saved device (and disconnects it).
  Future<void> forget(BleDeviceKind kind) async {
    await disconnect(kind);
    await FitStorage.forgetBleDevice(kind.storageKey);
    _setLink(kind, state.link(kind).copyWith(clearSaved: true));
  }

  /// The person saved or dismissed the scale reading.
  void clearWeight() => state = state.withWeight(null, null);

  /// Test hook: feed raw bytes as if they came from the device.
  @visibleForTesting
  void debugReceive(BleDeviceKind kind, List<int> bytes) =>
      _onData(kind, bytes);
}

final bleDevicesProvider =
    NotifierProvider<BleDevicesNotifier, BleDevicesState>(
      BleDevicesNotifier.new,
    );
