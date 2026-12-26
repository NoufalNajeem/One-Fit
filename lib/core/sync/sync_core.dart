import 'dart:convert';

/// One synced record: a row of `user_records` (or a field of `profiles`,
/// which uses the reserved collection [SyncRecord.profileCollection]).
class SyncRecord {
  const SyncRecord({
    required this.collection,
    required this.id,
    required this.payload,
    required this.updatedAt,
    this.deleted = false,
    this.recordDate,
  });

  /// Profile, settings and cycle settings travel as records of this
  /// collection (ids [profileId], [settingsId], [cycleSettingsId]) and are
  /// stored in the `profiles` table.
  static const profileCollection = '_profile';
  static const profileId = 'profile';
  static const settingsId = 'settings';
  static const cycleSettingsId = 'cycle_settings';

  final String collection;
  final String id;

  /// JSON-safe value (maps, lists, strings, numbers, bools, null).
  final Object? payload;

  /// UTC.
  final DateTime updatedAt;
  final bool deleted;

  /// yyyy-MM-dd when the record belongs to a day.
  final String? recordDate;

  String get key => keyOf(collection, id);
  static String keyOf(String collection, String id) => '$collection/$id';

  /// Stable fingerprint of the content (not the time).
  String get hash => SyncCore.hashOf(deleted ? null : payload, deleted);

  SyncRecord copyWith({DateTime? updatedAt, bool? deleted, Object? payload}) =>
      SyncRecord(
        collection: collection,
        id: id,
        payload: payload ?? this.payload,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        recordDate: recordDate,
      );

  Map<String, dynamic> toRow(String userId) => {
    'user_id': userId,
    'collection': collection,
    'id': id,
    'record_date': recordDate,
    'payload': deleted ? null : payload,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
  };

  factory SyncRecord.fromRow(Map<dynamic, dynamic> row) => SyncRecord(
    collection: row['collection'] as String,
    id: row['id'] as String,
    payload: row['payload'],
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
    deleted: (row['deleted'] as bool?) ?? false,
    recordDate: row['record_date'] as String?,
  );

  @override
  String toString() =>
      'SyncRecord($key, ${deleted ? 'deleted' : 'live'}, $updatedAt)';
}

/// What sync remembers about a record: the content fingerprint it last saw
/// locally, when that content changed, and whether the cloud has it.
class SyncMeta {
  const SyncMeta({
    required this.hash,
    required this.updatedAt,
    required this.synced,
  });

  final String hash;
  final DateTime updatedAt;
  final bool synced;

  Map<String, dynamic> toMap() => {
    'hash': hash,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'synced': synced,
  };

  factory SyncMeta.fromMap(Map<dynamic, dynamic> m) => SyncMeta(
    hash: m['hash'] as String,
    updatedAt: DateTime.parse(m['updatedAt'] as String).toUtc(),
    synced: (m['synced'] as bool?) ?? false,
  );
}

/// Result of a merge: records to write into Hive, and records to upload.
class MergeResult {
  const MergeResult({required this.toLocal, required this.toUpload});

  final List<SyncRecord> toLocal;
  final List<SyncRecord> toUpload;
}

/// Pure sync logic, unit-tested.
abstract final class SyncCore {
  static final epoch = DateTime.utc(1970);

  /// Deterministic JSON (map keys sorted) for fingerprints.
  static String canonical(Object? v) => jsonEncode(_sorted(jsonSafe(v)));

  static Object? _sorted(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => '$k').toList()..sort();
      return {for (final k in keys) k: _sorted(v[k])};
    }
    if (v is List) return [for (final e in v) _sorted(e)];
    return v;
  }

  static String hashOf(Object? payload, bool deleted) =>
      deleted ? '<deleted>' : canonical(payload);

  /// Makes a Hive value JSON-safe: string keys, DateTime as ISO text.
  static Object? jsonSafe(Object? v) {
    if (v == null || v is String || v is bool || v is num) return v;
    if (v is DateTime) return v.toIso8601String();
    if (v is Map) {
      return {for (final e in v.entries) '${e.key}': jsonSafe(e.value)};
    }
    if (v is Iterable) return [for (final e in v) jsonSafe(e)];
    return v.toString();
  }

  /// Compares the current local records with what sync last saw.
  /// Returns every local record with its real change time (new or edited
  /// ones get [now]; unchanged ones keep their time), tombstones for records
  /// that disappeared, and the updated metadata.
  static ({List<SyncRecord> records, Map<String, SyncMeta> meta}) detect({
    required List<SyncRecord> current,
    required Map<String, SyncMeta> meta,
    required DateTime now,
  }) {
    final out = <SyncRecord>[];
    final next = <String, SyncMeta>{};
    final seen = <String>{};
    for (final r in current) {
      seen.add(r.key);
      final m = meta[r.key];
      final h = r.hash;
      if (m != null && m.hash == h) {
        out.add(r.copyWith(updatedAt: m.updatedAt));
        next[r.key] = m;
      } else {
        out.add(r.copyWith(updatedAt: now));
        next[r.key] = SyncMeta(hash: h, updatedAt: now, synced: false);
      }
    }
    // Gone since last time: deleted locally.
    for (final e in meta.entries) {
      if (seen.contains(e.key)) continue;
      final parts = e.key.split('/');
      final collection = parts.first;
      final id = parts.sublist(1).join('/');
      if (e.value.hash == '<deleted>') {
        out.add(
          SyncRecord(
            collection: collection,
            id: id,
            payload: null,
            updatedAt: e.value.updatedAt,
            deleted: true,
          ),
        );
        next[e.key] = e.value;
        continue;
      }
      out.add(
        SyncRecord(
          collection: collection,
          id: id,
          payload: null,
          updatedAt: now,
          deleted: true,
        ),
      );
      next[e.key] = SyncMeta(hash: '<deleted>', updatedAt: now, synced: false);
    }
    return (records: out, meta: next);
  }

  /// Last write wins per record (by UTC time; a tie keeps the cloud copy).
  /// Records that exist on one side only are copied to the other, so new
  /// guest entries are never lost. [preferRemote] lists keys where the cloud
  /// copy wins regardless of time (the profile of an existing account when
  /// signing in on a phone that was used as a guest).
  static MergeResult merge({
    required List<SyncRecord> local,
    required List<SyncRecord> remote,
    Set<String> preferRemote = const {},
  }) {
    final l = {for (final r in local) r.key: r};
    final r = {for (final x in remote) x.key: x};
    final toLocal = <SyncRecord>[];
    final toUpload = <SyncRecord>[];
    for (final key in {...l.keys, ...r.keys}) {
      final a = l[key];
      final b = r[key];
      if (b == null) {
        toUpload.add(a!);
        continue;
      }
      if (a == null) {
        if (!b.deleted) toLocal.add(b);
        continue;
      }
      if (a.hash == b.hash) continue;
      final remoteWins =
          preferRemote.contains(key) || !a.updatedAt.isAfter(b.updatedAt);
      if (remoteWins) {
        toLocal.add(b);
      } else {
        toUpload.add(a);
      }
    }
    return MergeResult(toLocal: toLocal, toUpload: toUpload);
  }
}
