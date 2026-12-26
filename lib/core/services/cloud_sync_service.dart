import 'dart:async';
import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';

import '../storage/fit_storage.dart';
import '../sync/sync_codec.dart';
import '../sync/sync_core.dart';
import 'cloud_backend.dart';
import 'progress_photo_service.dart';

/// Photo files on this phone, by stored file name.
abstract class PhotoFiles {
  Future<Uint8List?> read(String fileName);
  Future<void> write(String fileName, Uint8List bytes);
}

class StorePhotoFiles implements PhotoFiles {
  StorePhotoFiles(this._store);

  final ProgressPhotoStore _store;

  @override
  Future<Uint8List?> read(String fileName) async {
    try {
      await _store.ensureReady();
      final f = _store.fileSync(fileName);
      return await f.exists() ? await f.readAsBytes() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String fileName, Uint8List bytes) async {
    await _store.ensureReady();
    await _store.fileSync(fileName).writeAsBytes(bytes, flush: true);
  }
}

class SyncReport {
  const SyncReport({this.downloaded = 0, this.uploaded = 0});

  final int downloaded;
  final int uploaded;

  bool get changedLocal => downloaded > 0;

  @override
  String toString() => 'SyncReport(down $downloaded, up $uploaded)';
}

/// Two-way, offline-first sync between the Hive boxes and the cloud.
///
/// * Every local save lands in Hive first. [watch] notices it and, a few
///   seconds later, [push]es what changed (new, edited, deleted).
/// * [pull] (sign-in, app start, resume) fetches the account, merges it
///   last-write-wins per record, writes the winners into Hive and uploads
///   the local winners. New guest entries are never dropped.
/// * [clearLocal] (sign-out) empties this phone for the next person.
class CloudSyncService {
  CloudSyncService({
    required this.backend,
    this.photos,
    this.avatar,
    DateTime Function()? now,
    this.debounce = const Duration(seconds: 3),
  }) : _now = now ?? DateTime.now;

  final CloudBackend backend;
  final PhotoFiles? photos;

  /// The profile picture's folder: backed up next to the progress photos
  /// (same private per-user folder), so it comes back on sign-in.
  final PhotoFiles? avatar;
  final DateTime Function() _now;
  final Duration debounce;

  static const _metaKey = 'meta';
  static const _photosKey = 'photos';
  static const _avatarKey = 'avatar';
  static const _choiceKey = 'auth_choice';
  static const _lastSyncKey = 'last_sync';
  static const _dailyKey = 'daily_backup_day';

  /// 'guest' or 'account' once the person chose on the sign-in screen.
  static String? get authChoice =>
      Hive.box<dynamic>(FitStorage.syncBoxName).get(_choiceKey) as String?;

  static Future<void> setAuthChoice(String? choice) async {
    final box = Hive.box<dynamic>(FitStorage.syncBoxName);
    if (choice == null) {
      await box.delete(_choiceKey);
    } else {
      await box.put(_choiceKey, choice);
    }
  }

  static DateTime? get lastSync {
    final v = Hive.box<dynamic>(FitStorage.syncBoxName).get(_lastSyncKey);
    return v is String ? DateTime.tryParse(v) : null;
  }

  /// The day ('yyyy-MM-dd') of the last full sync, for the morning backup.
  static String? get lastDailyBackup =>
      Hive.box<dynamic>(FitStorage.syncBoxName).get(_dailyKey) as String?;

  /// No full sync yet today: the first open of the day backs up yesterday.
  /// Pure, so tested.
  static bool dailyDue(String? lastDay, DateTime now) =>
      lastDay != FitStorage.dateKey(now);

  /// The last sync is old enough that coming back to the app should check
  /// for changes from other phones. Pure, so tested.
  static bool stale(
    DateTime? lastSync,
    DateTime now, {
    Duration after = const Duration(minutes: 15),
  }) => lastSync == null || now.difference(lastSync) >= after;

  Box<dynamic> get _box => Hive.box<dynamic>(FitStorage.syncBoxName);

  Map<String, SyncMeta> _loadMeta() {
    final raw = _box.get(_metaKey);
    if (raw is! Map) return {};
    return {
      for (final e in raw.entries)
        if (e.value is Map) '${e.key}': SyncMeta.fromMap(e.value as Map),
    };
  }

  Future<void> _saveMeta(Map<String, SyncMeta> meta) => _box.put(_metaKey, {
    for (final e in meta.entries) e.key: e.value.toMap(),
  });

  Map<String, String> _uploadedPhotos() {
    final raw = _box.get(_photosKey);
    return raw is Map
        ? {for (final e in raw.entries) '${e.key}': '${e.value}'}
        : {};
  }

  // One sync at a time.
  Future<void> _tail = Future.value();
  Future<T> _locked<T>(Future<T> Function() run) {
    final next = _tail.then((_) => run());
    _tail = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// True while sync itself writes into Hive (so it is not seen as edits).
  bool _applying = false;

  static const _profileKeys = {
    '${SyncRecord.profileCollection}/${SyncRecord.profileId}',
    '${SyncRecord.profileCollection}/${SyncRecord.settingsId}',
    '${SyncRecord.profileCollection}/${SyncRecord.cycleSettingsId}',
  };

  /// Fetches the account and merges it with this phone.
  /// [firstLogin]: signing in on this phone; when the account already has a
  /// profile, it replaces the local one (the person's own goals and body
  /// numbers), while local food, water, workouts... are merged in.
  Future<SyncReport> pull(String uid, {bool firstLogin = false}) =>
      _locked(() async {
        final now = _now().toUtc();
        final det = SyncCore.detect(
          current: SyncCodec.readAll(),
          meta: _loadMeta(),
          now: now,
        );
        final meta = det.meta;
        // Change times are kept even if the network fails below.
        await _saveMeta(meta);
        final remoteProfile = await backend.fetchProfile(uid);
        final remote = [...?remoteProfile, ...await backend.fetchRecords(uid)];
        final res = SyncCore.merge(
          local: det.records,
          remote: remote,
          preferRemote: firstLogin && remoteProfile != null
              ? _profileKeys
              : const {},
        );
        if (res.toLocal.isNotEmpty) {
          _applying = true;
          try {
            await SyncCodec.writeAll(res.toLocal);
          } finally {
            _applying = false;
          }
          for (final r in res.toLocal) {
            meta[r.key] = SyncMeta(
              hash: r.hash,
              updatedAt: r.updatedAt,
              synced: true,
            );
          }
        }
        // Same on both sides: nothing to send.
        final changed = {
          ...res.toLocal.map((r) => r.key),
          ...res.toUpload.map((r) => r.key),
        };
        final remoteKeys = {for (final r in remote) r.key};
        for (final e in meta.entries.toList()) {
          if (!changed.contains(e.key) && remoteKeys.contains(e.key)) {
            meta[e.key] = SyncMeta(
              hash: e.value.hash,
              updatedAt: e.value.updatedAt,
              synced: true,
            );
          }
        }
        final up = await _upload(uid, res.toUpload, meta);
        await _downloadMissingPhotos(uid);
        final gotAvatar = await _syncAvatar(uid);
        await _saveMeta(meta);
        await _box.put(_lastSyncKey, _now().toUtc().toIso8601String());
        await _box.put(_dailyKey, FitStorage.dateKey(_now()));
        return SyncReport(
          downloaded: res.toLocal.length + (gotAvatar ? 1 : 0),
          uploaded: up,
        );
      });

  /// Notes the time of local changes (no network). Runs right after each
  /// change, so an edit made offline keeps its real time and can't beat a
  /// newer edit from another phone later.
  Future<void> stamp() => _locked(() async {
    final det = SyncCore.detect(
      current: SyncCodec.readAll(),
      meta: _loadMeta(),
      now: _now().toUtc(),
    );
    await _saveMeta(det.meta);
  });

  /// Uploads what changed on this phone since the last sync.
  Future<SyncReport> push(String uid) => _locked(() async {
    final det = SyncCore.detect(
      current: SyncCodec.readAll(),
      meta: _loadMeta(),
      now: _now().toUtc(),
    );
    final pending = [
      for (final r in det.records)
        if (!(det.meta[r.key]?.synced ?? false)) r,
    ];
    await _saveMeta(det.meta);
    final up = await _upload(uid, pending, det.meta);
    await _saveMeta(det.meta);
    await _syncAvatar(uid);
    if (up > 0) {
      await _box.put(_lastSyncKey, _now().toUtc().toIso8601String());
    }
    return SyncReport(uploaded: up);
  });

  Future<int> _upload(
    String uid,
    List<SyncRecord> records,
    Map<String, SyncMeta> meta,
  ) async {
    if (records.isEmpty) return 0;
    final profileParts = records
        .where((r) => r.collection == SyncRecord.profileCollection)
        .toList();
    final rest = records
        .where((r) => r.collection != SyncRecord.profileCollection)
        .toList();
    if (profileParts.isNotEmpty) {
      // The row holds all three parts: send the current local ones.
      final local = {
        for (final r in SyncCodec.readAll())
          if (r.collection == SyncRecord.profileCollection) r.id: r,
      };
      var newest = SyncCore.epoch;
      for (final k in _profileKeys) {
        final t = meta[k]?.updatedAt;
        if (t != null && t.isAfter(newest)) newest = t;
      }
      await backend.upsertProfile(
        uid,
        profile: local[SyncRecord.profileId]?.payload,
        settings: local[SyncRecord.settingsId]?.payload,
        cycleSettings: local[SyncRecord.cycleSettingsId]?.payload,
        updatedAt: newest,
      );
    }
    if (rest.isNotEmpty) await backend.upsertRecords(uid, rest);
    for (final r in records) {
      final m = meta[r.key];
      meta[r.key] = SyncMeta(
        hash: m?.hash ?? r.hash,
        updatedAt: m?.updatedAt ?? r.updatedAt,
        synced: true,
      );
    }
    await _uploadPhotos(uid, rest);
    return records.length;
  }

  Future<void> _uploadPhotos(String uid, List<SyncRecord> records) async {
    final files = photos;
    if (files == null) return;
    final photoRecords = records
        .where(
          (r) =>
              r.collection ==
              SyncCodec.collectionOf(FitStorage.progressPhotosBoxName),
        )
        .toList();
    if (photoRecords.isEmpty) return;
    final uploaded = _uploadedPhotos();
    final gone = <String>[];
    for (final r in photoRecords) {
      if (r.deleted) {
        final name = uploaded.remove(r.id);
        if (name != null) gone.add(name);
        continue;
      }
      final name = (r.payload as Map?)?['fileName'] as String?;
      if (name == null || uploaded[r.id] == name) continue;
      final bytes = await files.read(name);
      if (bytes == null) continue;
      await backend.uploadPhoto(uid, name, bytes);
      uploaded[r.id] = name;
    }
    if (gone.isNotEmpty) await backend.deletePhotos(uid, gone);
    await _box.put(_photosKey, uploaded);
  }

  /// Keeps the profile picture in the cloud in step with the profile:
  /// uploads a new one (removing the old), downloads it when this phone
  /// doesn't have it (a new phone or after signing in again), removes it
  /// when the picture was removed. Returns true when it downloaded one.
  Future<bool> _syncAvatar(String uid) async {
    final files = avatar;
    if (files == null) return false;
    final name = FitStorage.loadProfile().avatarFileName;
    final sent = _box.get(_avatarKey) as String?;
    if (name == null) {
      if (sent != null) {
        await backend.deletePhotos(uid, [sent]);
        await _box.delete(_avatarKey);
      }
      return false;
    }
    final bytes = await files.read(name);
    if (bytes != null) {
      if (sent == name) return false;
      await backend.uploadPhoto(uid, name, bytes);
      if (sent != null) await backend.deletePhotos(uid, [sent]);
      await _box.put(_avatarKey, name);
      return false;
    }
    final remote = await backend.downloadPhoto(uid, name);
    if (remote == null) return false;
    await files.write(name, remote);
    await _box.put(_avatarKey, name);
    return true;
  }

  Future<void> _downloadMissingPhotos(String uid) async {
    final files = photos;
    if (files == null) return;
    final uploaded = _uploadedPhotos();
    for (final v in Hive.box<dynamic>(
      FitStorage.progressPhotosBoxName,
    ).values.whereType<Map>()) {
      final id = v['id'] as String?;
      final name = v['fileName'] as String?;
      if (id == null || name == null) continue;
      if (await files.read(name) != null) continue;
      final bytes = await backend.downloadPhoto(uid, name);
      if (bytes == null) continue;
      await files.write(name, bytes);
      uploaded[id] = name;
    }
    await _box.put(_photosKey, uploaded);
  }

  // ------------------------------------------------------------- watching

  final List<StreamSubscription<BoxEvent>> _subs = [];
  Timer? _debounce;

  /// Pushes a few seconds after any local change. [onSynced] runs after
  /// each push (for the "Last synced" line).
  void watch(
    String uid, {
    void Function(SyncReport)? onSynced,
    void Function(Object)? onError,
  }) {
    stopWatching();
    for (final name in SyncCodec.watchedBoxes) {
      _subs.add(
        Hive.box<dynamic>(name).watch().listen((_) {
          if (_applying) return;
          _stampSoon();
          _debounce?.cancel();
          _debounce = Timer(debounce, () {
            push(uid).then(
              (r) => onSynced?.call(r),
              onError: (Object e) => onError?.call(e),
            );
          });
        }),
      );
    }
  }

  Timer? _stampTimer;

  // Several boxes change together (a food log and its totals): note the
  // time once they settle.
  void _stampSoon() {
    _stampTimer?.cancel();
    _stampTimer = Timer(const Duration(milliseconds: 300), () {
      stamp().catchError((_) {});
    });
  }

  void stopWatching() {
    _stampTimer?.cancel();
    _stampTimer = null;
    _debounce?.cancel();
    _debounce = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  /// Empties this phone (sign-out): every box, sync state and the choice
  /// made on the sign-in screen, so the next person starts fresh.
  Future<void> clearLocal() async {
    stopWatching();
    _applying = true;
    try {
      await FitStorage.deleteAllData();
      await _box.clear();
    } finally {
      _applying = false;
    }
  }

  /// Forgets what was synced (after the cloud copy was wiped), keeping the
  /// sign-in choice.
  Future<void> forgetSynced() async {
    await _box.delete(_metaKey);
    await _box.delete(_photosKey);
    await _box.delete(_avatarKey);
    await _box.delete(_lastSyncKey);
  }
}
