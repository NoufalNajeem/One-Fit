import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fitness_models.dart';
import '../services/sensor_health_service.dart';
import '../storage/fit_storage.dart';
import 'fit_providers.dart';

/// Sleep, heart rate and distance from Health Connect / Apple Health, one
/// snapshot per day, newest first. Empty until Health returns real data.
class HealthVitalsNotifier extends Notifier<List<HealthVitalsSnapshot>> {
  @override
  List<HealthVitalsSnapshot> build() => FitStorage.loadAllHealthVitals();

  /// Reads today's vitals from Health (no prompt) and keeps them. Returns
  /// the snapshot, or null when Health had nothing or is unavailable.
  Future<HealthVitalsSnapshot?> syncFromHealth() async {
    if (!ref.read(watchDataEnabledProvider)) return null;
    final dateKey = ref.read(currentDateKeyProvider);
    final snap = await SensorHealthService.instance.fetchTodayVitals(dateKey);
    if (snap == null) return null;
    await save(snap);
    return snap;
  }

  Future<void> save(HealthVitalsSnapshot snap) async {
    state = [snap, ...state.where((v) => v.dateKey != snap.dateKey)]
      ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
    await FitStorage.saveHealthVitals(snap);
  }
}

/// Settings switch "Health Connect" (Apple Health on iPhone): read anything
/// from Health at all (steps, sleep, heart rate, distance). Off stops every
/// Health read and hides the watch data; on-phone step counting still works.
class WatchDataEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => FitStorage.loadWatchDataEnabled();

  Future<void> set(bool on) async {
    state = on;
    await FitStorage.saveWatchDataEnabled(on);
  }
}

final watchDataEnabledProvider =
    NotifierProvider<WatchDataEnabledNotifier, bool>(
      WatchDataEnabledNotifier.new,
    );

final healthVitalsProvider =
    NotifierProvider<HealthVitalsNotifier, List<HealthVitalsSnapshot>>(
      HealthVitalsNotifier.new,
    );

/// Today's vitals, or null when Health has given nothing today.
final todayVitalsProvider = Provider<HealthVitalsSnapshot?>((ref) {
  if (!ref.watch(watchDataEnabledProvider)) return null;
  final key = ref.watch(currentDateKeyProvider);
  final all = ref.watch(healthVitalsProvider);
  for (final v in all) {
    if (v.dateKey == key) return v;
  }
  return null;
});
