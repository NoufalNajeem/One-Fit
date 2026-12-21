import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../utils/ble_parsers.dart';

/// The two kinds of Bluetooth device Fit One talks to directly.
enum BleDeviceKind {
  heartRate('hr', BleUuids.heartRateService, BleUuids.heartRateMeasurement),
  scale('scale', BleUuids.weightScaleService, BleUuids.weightMeasurement);

  const BleDeviceKind(this.storageKey, this.service, this.characteristic);

  /// Key used to remember the last paired device in storage.
  final String storageKey;
  final String service;
  final String characteristic;
}

class BleFoundDevice {
  const BleFoundDevice({required this.id, required this.name, this.rssi});

  final String id;
  final String name;
  final int? rssi;
}

/// Everything the app needs from Bluetooth, behind an interface so widget
/// tests, emulators and desktop builds use a fake (or nothing) instead.
abstract class BleGateway {
  /// True on a phone with Bluetooth LE hardware.
  Future<bool> isAvailable();

  /// Asks for the Bluetooth permissions this Android version needs.
  Future<bool> requestPermissions();

  /// Devices advertising the [kind]'s standard service, updated as found.
  /// Stops by itself after [timeout].
  Stream<List<BleFoundDevice>> scan(BleDeviceKind kind, {Duration timeout});

  Future<void> stopScan();

  /// Connects and subscribes to the measurement characteristic. The stream
  /// carries raw notification bytes and closes when the device disconnects.
  Future<Stream<List<int>>> connect(
    BleDeviceKind kind,
    String deviceId, {
    Duration timeout,
  });

  Future<void> disconnect(BleDeviceKind kind);
}

/// Used where Bluetooth cannot exist (tests, desktop, web).
class UnavailableBleGateway implements BleGateway {
  const UnavailableBleGateway();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Stream<List<BleFoundDevice>> scan(
    BleDeviceKind kind, {
    Duration timeout = const Duration(seconds: 12),
  }) => const Stream.empty();

  @override
  Future<void> stopScan() async {}

  @override
  Future<Stream<List<int>>> connect(
    BleDeviceKind kind,
    String deviceId, {
    Duration timeout = const Duration(seconds: 15),
  }) async => throw StateError('Bluetooth is not available on this device');

  @override
  Future<void> disconnect(BleDeviceKind kind) async {}
}

/// Real Bluetooth through flutter_blue_plus. Every platform call is guarded.
class FlutterBluePlusGateway implements BleGateway {
  FlutterBluePlusGateway();

  final Map<BleDeviceKind, _Link> _links = {};

  static bool get _isPhone => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<bool> isAvailable() async {
    if (!_isPhone) return false;
    try {
      return await FlutterBluePlus.isSupported;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    if (!_isPhone) return false;
    // iOS asks by itself the first time Bluetooth is used.
    if (Platform.isIOS) return true;
    try {
      final result = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        // Only declared up to Android 11, where scanning needs it; on newer
        // versions this returns at once without a prompt.
        Permission.locationWhenInUse,
      ].request();
      bool ok(Permission p) =>
          result[p]?.isGranted == true || result[p]?.isLimited == true;
      return ok(Permission.bluetoothScan) && ok(Permission.bluetoothConnect);
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<List<BleFoundDevice>> scan(
    BleDeviceKind kind, {
    Duration timeout = const Duration(seconds: 12),
  }) {
    late final StreamController<List<BleFoundDevice>> out;
    StreamSubscription<List<ScanResult>>? results;
    Timer? guard;
    void finish() {
      results?.cancel();
      results = null;
      guard?.cancel();
      if (!out.isClosed) out.close();
    }

    out = StreamController<List<BleFoundDevice>>(
      onListen: () async {
        if (!await isAvailable()) return finish();
        try {
          results = FlutterBluePlus.scanResults.listen((list) {
            if (out.isClosed) return;
            out.add([
              for (final r in list)
                BleFoundDevice(
                  id: r.device.remoteId.str,
                  name: _nameOf(r),
                  rssi: r.rssi,
                ),
            ]);
          }, onError: (_) => finish());
          await FlutterBluePlus.startScan(
            withServices: [Guid(kind.service)],
            timeout: timeout,
          );
          // The plugin stops scanning after [timeout]; end the stream too.
          guard = Timer(timeout + const Duration(milliseconds: 500), finish);
        } catch (_) {
          finish();
        }
      },
      onCancel: () {
        finish();
        return stopScan();
      },
    );
    return out.stream;
  }

  static String _nameOf(ScanResult r) {
    final adv = r.advertisementData.advName.trim();
    if (adv.isNotEmpty) return adv;
    final platform = r.device.platformName.trim();
    return platform.isNotEmpty ? platform : 'Unnamed device';
  }

  @override
  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  @override
  Future<Stream<List<int>>> connect(
    BleDeviceKind kind,
    String deviceId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    await disconnect(kind);
    final device = BluetoothDevice.fromId(deviceId);
    await device.connect(timeout: timeout);
    try {
      final services = await device.discoverServices().timeout(timeout);
      BluetoothCharacteristic? target;
      for (final s in services) {
        if (!BleUuids.matches(s.uuid.str, kind.service)) continue;
        for (final c in s.characteristics) {
          if (BleUuids.matches(c.uuid.str, kind.characteristic)) target = c;
        }
      }
      if (target == null) {
        throw StateError('This device does not have the standard service');
      }
      final link = _Link(device);
      _links[kind] = link;
      link.valueSub = target.onValueReceived.listen(
        link.controller.add,
        onError: (_) {},
      );
      link.stateSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) link.close();
      });
      await target.setNotifyValue(true).timeout(timeout);
      return link.controller.stream;
    } catch (e) {
      try {
        await device.disconnect();
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<void> disconnect(BleDeviceKind kind) async {
    final link = _links.remove(kind);
    if (link == null) return;
    link.close();
    try {
      await link.device.disconnect();
    } catch (_) {}
  }
}

class _Link {
  _Link(this.device);

  final BluetoothDevice device;
  final StreamController<List<int>> controller =
      StreamController<List<int>>.broadcast();
  StreamSubscription<List<int>>? valueSub;
  StreamSubscription<BluetoothConnectionState>? stateSub;

  void close() {
    valueSub?.cancel();
    stateSub?.cancel();
    valueSub = null;
    stateSub = null;
    if (!controller.isClosed) controller.close();
  }
}
