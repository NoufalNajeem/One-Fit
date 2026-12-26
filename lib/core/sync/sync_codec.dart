import 'package:hive_flutter/hive_flutter.dart';

import '../storage/fit_storage.dart';
import 'sync_core.dart';

/// Turns the Hive boxes into [SyncRecord]s and writes records back.
///
/// * profile box `current_user` -> profiles.profile
/// * a few device-independent settings (theme, haptics, demos) ->
///   profiles.settings
/// * cycle settings -> profiles.cycle_settings; each period -> collection
///   `cycle_ranges` (id = start date); each day's log -> `cycle_daily_logs`
/// * every other box: one record per key, collection = box name without
///   the `fitone_` prefix (food_logs, water_logs, workout_sessions, ...)
abstract final class SyncCodec {
  static const _prefix = 'fitone_';

  /// Boxes synced one record per key.
  static const recordBoxes = [
    FitStorage.foodLogBoxName,
    FitStorage.customFoodsBoxName,
    FitStorage.customExercisesBoxName,
    FitStorage.waterLogBoxName,
    FitStorage.weightLogBoxName,
    FitStorage.bodyMeasurementsBoxName,
    FitStorage.progressPhotosBoxName,
    FitStorage.dietBoxName,
    FitStorage.stepSnapshotsBoxName,
    FitStorage.routinesBoxName,
    FitStorage.sessionsBoxName,
    FitStorage.healthVitalsBoxName,
    FitStorage.savedMealsBoxName,
  ];

  /// Every box whose changes should trigger a sync.
  static const watchedBoxes = [
    ...recordBoxes,
    FitStorage.profileBoxName,
    FitStorage.settingsBoxName,
    FitStorage.cycleBoxName,
  ];

  /// Settings that follow the user to a new phone. Device things (paired
  /// Bluetooth devices, permission prompts, step baselines) stay local.
  static const syncedSettings = [
    'dark_mode',
    'theme_auto',
    'theme_dark_from',
    'theme_light_from',
    'haptics_enabled',
    'move_demos_on',
  ];

  static const cycleRanges = 'cycle_ranges';
  static const cycleDailyLogs = 'cycle_daily_logs';

  static String collectionOf(String boxName) =>
      boxName.startsWith(_prefix) ? boxName.substring(_prefix.length) : boxName;

  static String boxOf(String collection) => '$_prefix$collection';

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}');

  /// yyyy-MM-dd the record belongs to, if any.
  static String? dateOf(String id, Object? payload) {
    if (_day.hasMatch(id)) return id.substring(0, 10);
    if (payload is Map) {
      for (final f in [
        'dateKey',
        'date',
        'loggedAt',
        'startedAt',
        'recordedAt',
        'createdAt',
        'start',
      ]) {
        final v = payload[f];
        if (v is String && _day.hasMatch(v)) return v.substring(0, 10);
      }
    }
    return null;
  }

  static SyncRecord _rec(String collection, String id, Object? value) {
    final payload = SyncCore.jsonSafe(value);
    return SyncRecord(
      collection: collection,
      id: id,
      payload: payload,
      updatedAt: SyncCore.epoch,
      recordDate: dateOf(id, payload),
    );
  }

  /// Everything on this phone as records (times are filled in by
  /// [SyncCore.detect]).
  static List<SyncRecord> readAll() {
    final out = <SyncRecord>[];
    final profile = Hive.box<dynamic>(FitStorage.profileBoxName)
        .get('current_user');
    if (profile is Map) {
      out.add(
        _rec(SyncRecord.profileCollection, SyncRecord.profileId, profile),
      );
    }
    final settingsBox = Hive.box<dynamic>(FitStorage.settingsBoxName);
    final settings = {
      for (final k in syncedSettings)
        if (settingsBox.containsKey(k)) k: settingsBox.get(k),
    };
    if (settings.isNotEmpty) {
      out.add(
        _rec(SyncRecord.profileCollection, SyncRecord.settingsId, settings),
      );
    }
    final cycle = Hive.box<dynamic>(FitStorage.cycleBoxName);
    final cs = cycle.get('settings');
    if (cs is Map) {
      out.add(
        _rec(SyncRecord.profileCollection, SyncRecord.cycleSettingsId, cs),
      );
    }
    final periods = cycle.get('periods');
    if (periods is List) {
      for (final p in periods.whereType<Map>()) {
        final start = p['start'];
        if (start is String && start.length >= 10) {
          out.add(_rec(cycleRanges, start.substring(0, 10), p));
        }
      }
    }
    final logs = cycle.get('logs');
    if (logs is Map) {
      for (final e in logs.entries) {
        if (e.value is Map) out.add(_rec(cycleDailyLogs, '${e.key}', e.value));
      }
    }
    for (final name in recordBoxes) {
      final box = Hive.box<dynamic>(name);
      final collection = collectionOf(name);
      for (final key in box.keys) {
        final v = box.get(key);
        // Starter templates are seeded on every phone: never synced.
        if (name == FitStorage.routinesBoxName &&
            v is Map &&
            v['isTemplate'] == true) {
          continue;
        }
        out.add(_rec(collection, '$key', v));
      }
    }
    return out;
  }

  /// Writes cloud records into Hive.
  static Future<void> writeAll(Iterable<SyncRecord> records) async {
    final cycle = Hive.box<dynamic>(FitStorage.cycleBoxName);
    List<Map<dynamic, dynamic>>? periods;
    Map<dynamic, dynamic>? logs;
    for (final r in records) {
      final v = r.payload;
      switch (r.collection) {
        case SyncRecord.profileCollection:
          if (r.deleted || v is! Map) continue;
          switch (r.id) {
            case SyncRecord.profileId:
              await Hive.box<dynamic>(FitStorage.profileBoxName)
                  .put('current_user', Map<String, dynamic>.from(v));
            case SyncRecord.settingsId:
              final box = Hive.box<dynamic>(FitStorage.settingsBoxName);
              for (final k in syncedSettings) {
                if (v.containsKey(k)) await box.put(k, v[k]);
              }
            case SyncRecord.cycleSettingsId:
              await cycle.put('settings', Map<String, dynamic>.from(v));
          }
        case cycleRanges:
          periods ??= [
            for (final p
                in (cycle.get('periods') as List?)?.whereType<Map>() ??
                    const <Map>[])
              p,
          ];
          periods.removeWhere((p) => '${p['start']}'.startsWith(r.id));
          if (!r.deleted && v is Map) periods.add(Map<String, dynamic>.from(v));
        case cycleDailyLogs:
          logs ??= Map<dynamic, dynamic>.of(
            (cycle.get('logs') as Map?) ?? const {},
          );
          if (r.deleted || v is! Map) {
            logs.remove(r.id);
          } else {
            logs[r.id] = Map<String, dynamic>.from(v);
          }
        default:
          final name = boxOf(r.collection);
          if (!recordBoxes.contains(name)) continue;
          final box = Hive.box<dynamic>(name);
          if (r.deleted) {
            await box.delete(r.id);
          } else if (v != null) {
            await box.put(r.id, v is Map ? Map<String, dynamic>.from(v) : v);
          }
      }
    }
    if (periods != null) {
      periods.sort((a, b) => '${a['start']}'.compareTo('${b['start']}'));
      await cycle.put('periods', periods);
    }
    if (logs != null) await cycle.put('logs', logs);
  }
}
