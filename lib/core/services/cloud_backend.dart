import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../sync/sync_core.dart';
import 'cloud_config.dart';

/// The cloud side of sync. [SupabaseBackend] in the app; tests use a fake.
abstract class CloudBackend {
  /// The profile row as three records (profile, settings, cycle settings),
  /// or null when this account has no row yet (a new account).
  Future<List<SyncRecord>?> fetchProfile(String uid);

  /// Writes the whole profile row; [updatedAt] is the newest part's time.
  Future<void> upsertProfile(
    String uid, {
    required Object? profile,
    required Object? settings,
    required Object? cycleSettings,
    required DateTime updatedAt,
  });

  /// Every record of the account, tombstones included.
  Future<List<SyncRecord>> fetchRecords(String uid);

  Future<void> upsertRecords(String uid, List<SyncRecord> records);

  Future<void> uploadPhoto(String uid, String fileName, Uint8List bytes);
  Future<Uint8List?> downloadPhoto(String uid, String fileName);
  Future<void> deletePhotos(String uid, List<String> fileNames);

  /// Removes every row and photo of the account (the account stays).
  Future<void> deleteAllData(String uid);

  /// Removes the data and then the account itself.
  Future<void> deleteAccount(String uid);
}

class SupabaseBackend implements CloudBackend {
  SupabaseBackend(this._db);

  final SupabaseClient _db;

  static const _pageSize = 1000;
  static const _chunk = 400;

  StorageFileApi get _photos => _db.storage.from(CloudConfig.photoBucket);

  @override
  Future<List<SyncRecord>?> fetchProfile(String uid) async {
    final row = await _db
        .from('profiles')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) return null;
    final at = DateTime.parse(row['updated_at'] as String).toUtc();
    SyncRecord part(String id, Object? v) => SyncRecord(
      collection: SyncRecord.profileCollection,
      id: id,
      payload: v,
      updatedAt: at,
    );
    return [
      if (row['profile'] is Map && (row['profile'] as Map).isNotEmpty)
        part(SyncRecord.profileId, row['profile']),
      if (row['settings'] is Map && (row['settings'] as Map).isNotEmpty)
        part(SyncRecord.settingsId, row['settings']),
      if (row['cycle_settings'] is Map)
        part(SyncRecord.cycleSettingsId, row['cycle_settings']),
    ];
  }

  @override
  Future<void> upsertProfile(
    String uid, {
    required Object? profile,
    required Object? settings,
    required Object? cycleSettings,
    required DateTime updatedAt,
  }) async {
    await _db.from('profiles').upsert({
      'user_id': uid,
      'profile': profile ?? <String, dynamic>{},
      'settings': settings ?? <String, dynamic>{},
      'cycle_settings': cycleSettings,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<List<SyncRecord>> fetchRecords(String uid) async {
    final out = <SyncRecord>[];
    for (var from = 0; ; from += _pageSize) {
      final rows = await _db
          .from('user_records')
          .select()
          .eq('user_id', uid)
          .order('collection')
          .order('id')
          .range(from, from + _pageSize - 1);
      out.addAll(rows.map(SyncRecord.fromRow));
      if (rows.length < _pageSize) break;
    }
    return out;
  }

  @override
  Future<void> upsertRecords(String uid, List<SyncRecord> records) async {
    for (var i = 0; i < records.length; i += _chunk) {
      final part = records.skip(i).take(_chunk);
      await _db.from('user_records').upsert([
        for (final r in part) r.toRow(uid),
      ]);
    }
  }

  @override
  Future<void> uploadPhoto(String uid, String fileName, Uint8List bytes) =>
      _photos.uploadBinary(
        '$uid/$fileName',
        bytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
      );

  @override
  Future<Uint8List?> downloadPhoto(String uid, String fileName) async {
    try {
      return await _photos.download('$uid/$fileName');
    } on StorageException {
      return null;
    }
  }

  @override
  Future<void> deletePhotos(String uid, List<String> fileNames) async {
    if (fileNames.isEmpty) return;
    await _photos.remove([for (final f in fileNames) '$uid/$f']);
  }

  Future<List<String>> _allPhotos(String uid) async {
    final files = await _photos.list(path: uid);
    return [for (final f in files) f.name];
  }

  @override
  Future<void> deleteAllData(String uid) async {
    await deletePhotos(uid, await _allPhotos(uid));
    await _db.from('user_records').delete().eq('user_id', uid);
    await _db.from('profiles').delete().eq('user_id', uid);
  }

  @override
  Future<void> deleteAccount(String uid) async {
    await deletePhotos(uid, await _allPhotos(uid));
    await _db.rpc<void>('delete_my_account');
  }
}
