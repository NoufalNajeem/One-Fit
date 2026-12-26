import 'dart:io';
import 'dart:typed_data';

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/cloud_provider.dart';
import 'package:fit_one/core/services/auth_service.dart';
import 'package:fit_one/core/services/cloud_backend.dart';
import 'package:fit_one/core/services/cloud_config.dart';
import 'package:fit_one/core/services/cloud_sync_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/sync/sync_codec.dart';
import 'package:fit_one/core/sync/sync_core.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/auth/auth_screen.dart';
import 'package:fit_one/features/profile/settings_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// The cloud, in memory, with the server's keep-newest rule.
class FakeBackend implements CloudBackend {
  Map<String, dynamic>? profileRow;
  final records = <String, SyncRecord>{};
  final photos = <String, Uint8List>{};
  int upserts = 0;

  @override
  Future<List<SyncRecord>?> fetchProfile(String uid) async {
    final row = profileRow;
    if (row == null) return null;
    final at = row['updated_at'] as DateTime;
    SyncRecord part(String id, Object? v) => SyncRecord(
      collection: SyncRecord.profileCollection,
      id: id,
      payload: v,
      updatedAt: at,
    );
    return [
      if (row['profile'] != null) part(SyncRecord.profileId, row['profile']),
      if (row['settings'] != null) part(SyncRecord.settingsId, row['settings']),
      if (row['cycle_settings'] != null)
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
    final old = profileRow?['updated_at'] as DateTime?;
    if (old != null && updatedAt.isBefore(old)) return;
    profileRow = {
      'profile': profile,
      'settings': settings,
      'cycle_settings': cycleSettings,
      'updated_at': updatedAt,
    };
  }

  @override
  Future<List<SyncRecord>> fetchRecords(String uid) async =>
      records.values.toList();

  @override
  Future<void> upsertRecords(String uid, List<SyncRecord> list) async {
    for (final r in list) {
      upserts++;
      final old = records[r.key];
      if (old != null && r.updatedAt.isBefore(old.updatedAt)) continue;
      records[r.key] = r;
    }
  }

  @override
  Future<void> uploadPhoto(
    String uid,
    String fileName,
    Uint8List bytes,
  ) async => photos[fileName] = bytes;

  @override
  Future<Uint8List?> downloadPhoto(String uid, String fileName) async =>
      photos[fileName];

  @override
  Future<void> deletePhotos(String uid, List<String> fileNames) async =>
      fileNames.forEach(photos.remove);

  @override
  Future<void> deleteAllData(String uid) async {
    records.clear();
    photos.clear();
    profileRow = null;
  }

  @override
  Future<void> deleteAccount(String uid) => deleteAllData(uid);
}

class FakePhotos implements PhotoFiles {
  final files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String fileName) async => files[fileName];

  @override
  Future<void> write(String fileName, Uint8List bytes) async =>
      files[fileName] = bytes;
}

void main() {
  const uid = 'user-1';
  final t0 = DateTime.utc(2026, 12, 20, 8);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.deleteAllData();
    await Hive.box<dynamic>(FitStorage.syncBoxName).clear();
  });

  SyncRecord rec(
    String id,
    Object? payload,
    DateTime at, {
    bool deleted = false,
    String collection = 'food_logs',
  }) => SyncRecord(
    collection: collection,
    id: id,
    payload: payload,
    updatedAt: at,
    deleted: deleted,
  );

  FoodLogEntry food(String id, {String name = 'Puttu', double kcal = 200}) =>
      FoodLogEntry(
        id: id,
        foodId: 'puttu',
        foodName: name,
        servingLabel: '1 piece',
        mealSlot: MealSlot.breakfast,
        servings: 1,
        calories: kcal,
        proteinG: 4,
        carbsG: 40,
        fatG: 1,
        loggedAt: DateTime(2026, 12, 24, 8, 30),
      );

  group('merge: last write wins, nothing new is lost', () {
    test('one side only is copied to the other', () {
      final r = SyncCore.merge(
        local: [
          rec('a', {'v': 1}, t0),
        ],
        remote: [
          rec('b', {'v': 2}, t0),
        ],
      );
      expect(r.toUpload.single.id, 'a');
      expect(r.toLocal.single.id, 'b');
    });

    test('the newer copy wins either way; a tie keeps the cloud copy', () {
      final later = t0.add(const Duration(minutes: 5));
      var r = SyncCore.merge(
        local: [
          rec('a', {'v': 'local'}, later),
        ],
        remote: [
          rec('a', {'v': 'cloud'}, t0),
        ],
      );
      expect(r.toUpload.single.payload, {'v': 'local'});
      expect(r.toLocal, isEmpty);
      r = SyncCore.merge(
        local: [
          rec('a', {'v': 'local'}, t0),
        ],
        remote: [
          rec('a', {'v': 'cloud'}, later),
        ],
      );
      expect(r.toLocal.single.payload, {'v': 'cloud'});
      r = SyncCore.merge(
        local: [
          rec('a', {'v': 'local'}, t0),
        ],
        remote: [
          rec('a', {'v': 'cloud'}, t0),
        ],
      );
      expect(r.toLocal.single.payload, {'v': 'cloud'});
    });

    test('deletes win when newer; a cloud-only tombstone is not copied', () {
      final later = t0.add(const Duration(hours: 1));
      var r = SyncCore.merge(
        local: [rec('a', null, later, deleted: true)],
        remote: [
          rec('a', {'v': 1}, t0),
        ],
      );
      expect(r.toUpload.single.deleted, isTrue);
      r = SyncCore.merge(
        local: const [],
        remote: [rec('gone', null, t0, deleted: true)],
      );
      expect(r.toLocal, isEmpty);
      expect(r.toUpload, isEmpty);
    });

    test('same content needs nothing; preferRemote overrides time', () {
      final later = t0.add(const Duration(hours: 1));
      expect(
        SyncCore.merge(
          local: [
            rec('a', {'x': 1, 'y': 2}, later),
          ],
          remote: [
            rec('a', {'y': 2, 'x': 1}, t0),
          ],
        ).toUpload,
        isEmpty,
      );
      final r = SyncCore.merge(
        local: [
          rec('a', {'v': 'guest'}, later),
        ],
        remote: [
          rec('a', {'v': 'account'}, t0),
        ],
        preferRemote: {'food_logs/a'},
      );
      expect(r.toLocal.single.payload, {'v': 'account'});
    });
  });

  group('detect: what changed on this phone', () {
    test(
      'new and edited get now; unchanged keep their time; gone = deleted',
      () {
        final now1 = t0;
        final first = SyncCore.detect(
          current: [
            rec('a', {'v': 1}, SyncCore.epoch),
            rec('b', {'v': 1}, SyncCore.epoch),
          ],
          meta: const {},
          now: now1,
        );
        expect(first.records.every((r) => r.updatedAt == now1), isTrue);
        final now2 = t0.add(const Duration(hours: 2));
        final second = SyncCore.detect(
          current: [
            rec('a', {'v': 1}, SyncCore.epoch),
            rec('c', {'v': 3}, SyncCore.epoch),
          ],
          meta: first.meta,
          now: now2,
        );
        final byId = {for (final r in second.records) r.id: r};
        expect(byId['a']!.updatedAt, now1);
        expect(byId['c']!.updatedAt, now2);
        expect(byId['b']!.deleted, isTrue);
        expect(byId['b']!.updatedAt, now2);
        // A tombstone keeps its time on the next run.
        final third = SyncCore.detect(
          current: [
            rec('a', {'v': 2}, SyncCore.epoch),
            rec('c', {'v': 3}, SyncCore.epoch),
          ],
          meta: second.meta,
          now: now2.add(const Duration(hours: 1)),
        );
        final t = {for (final r in third.records) r.id: r};
        expect(t['b']!.updatedAt, now2);
        expect(t['a']!.updatedAt, now2.add(const Duration(hours: 1)));
      },
    );
  });

  group('codec: Hive boxes as cloud records', () {
    test('profile, settings, cycle and logs; templates stay local', () async {
      await FitStorage.saveProfile(
        UserProfile.initial().copyWith(name: 'Anu', onboardingComplete: true),
      );
      await FitStorage.saveDarkMode(true);
      await FitStorage.addFoodLog(food('f1'));
      await FitStorage.saveCycleSettings(const CycleSettings(enabled: true));
      await FitStorage.saveCyclePeriods([
        CyclePeriodRange(
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 5),
        ),
      ]);
      await FitStorage.saveCycleLogs({
        '2026-12-02': const CycleDailyLog(
          dateKey: '2026-12-02',
          flow: FlowLevel.medium,
        ),
      });
      final all = {for (final r in SyncCodec.readAll()) r.key: r};
      expect(
        all.keys,
        containsAll([
          '_profile/profile',
          '_profile/settings',
          '_profile/cycle_settings',
          'food_logs/f1',
          'cycle_ranges/2026-12-01',
          'cycle_daily_logs/2026-12-02',
        ]),
      );
      expect(all['food_logs/f1']!.recordDate, '2026-12-24');
      expect(all.keys.any((k) => k.startsWith('routines/template_')), isFalse);
      expect((all['_profile/settings']!.payload as Map)['dark_mode'], isTrue);

      // Wipe and write back: the same data returns.
      final records = all.values.toList();
      await FitStorage.deleteAllData();
      await SyncCodec.writeAll(records);
      expect(FitStorage.loadProfile().name, 'Anu');
      expect(FitStorage.loadAllFoodLogs().single.id, 'f1');
      expect(FitStorage.loadCyclePeriods().single.end, DateTime(2026, 12, 5));
      expect(FitStorage.loadCycleLogs()['2026-12-02']!.flow, FlowLevel.medium);
      expect(FitStorage.loadDarkMode(), isTrue);
    });
  });

  group('engine with a fake cloud', () {
    late FakeBackend cloud;
    late FakePhotos files;
    var clock = t0;
    CloudSyncService service() =>
        CloudSyncService(backend: cloud, photos: files, now: () => clock);

    setUp(() {
      cloud = FakeBackend();
      files = FakePhotos();
      clock = t0;
    });

    test(
      'new account: the guest data goes up; a second push sends nothing',
      () async {
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(name: 'Anu'),
        );
        await FitStorage.addFoodLog(food('f1'));
        final s = service();
        final r = await s.pull(uid, firstLogin: true);
        expect(r.downloaded, 0);
        expect((cloud.profileRow!['profile'] as Map)['name'], 'Anu');
        expect(cloud.records.keys, contains('food_logs/f1'));
        final before = cloud.upserts;
        expect((await s.push(uid)).uploaded, 0);
        expect(cloud.upserts, before);
      },
    );

    test('existing account on a new phone: everything comes back', () async {
      cloud.profileRow = {
        'profile': UserProfile.initial()
            .copyWith(name: 'Anu', onboardingComplete: true)
            .toMap(),
        'settings': {'dark_mode': true},
        'cycle_settings': null,
        'updated_at': t0,
      };
      await cloud.upsertRecords(uid, [
        rec('f1', food('f1').toMap(), t0),
        rec(
          'w1',
          {'id': 'w1', 'ml': 250, 'loggedAt': '2026-12-24T09:00:00.000'},
          t0,
          collection: 'water_logs',
        ),
      ]);
      final r = await service().pull(uid, firstLogin: true);
      expect(r.changedLocal, isTrue);
      expect(FitStorage.loadProfile().name, 'Anu');
      expect(FitStorage.loadProfile().onboardingComplete, isTrue);
      expect(FitStorage.loadAllFoodLogs().single.foodName, 'Puttu');
      expect(FitStorage.loadDarkMode(), isTrue);
    });

    test(
      'guest signs into an old account: account profile wins, guest logs kept',
      () async {
        cloud.profileRow = {
          'profile': UserProfile.initial().copyWith(name: 'Anu').toMap(),
          'settings': {},
          'cycle_settings': null,
          'updated_at': t0,
        };
        await cloud.upsertRecords(uid, [rec('old', food('old').toMap(), t0)]);
        clock = t0.add(const Duration(days: 2));
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(name: 'Guest'),
        );
        await FitStorage.addFoodLog(food('new', name: 'Appam'));
        await service().pull(uid, firstLogin: true);
        expect(FitStorage.loadProfile().name, 'Anu');
        expect(FitStorage.loadAllFoodLogs().map((e) => e.id).toSet(), {
          'old',
          'new',
        });
        expect(cloud.records.keys, contains('food_logs/new'));
      },
    );

    test('edits and deletes are pushed; tombstones reach the cloud', () async {
      final s = service();
      await FitStorage.addFoodLog(food('f1'));
      await FitStorage.addFoodLog(food('f2'));
      await s.pull(uid, firstLogin: true);
      clock = t0.add(const Duration(hours: 1));
      await FitStorage.addFoodLog(food('f1', kcal: 350));
      await FitStorage.removeFoodLog('f2');
      final r = await s.push(uid);
      expect(r.uploaded, 2);
      expect((cloud.records['food_logs/f1']!.payload as Map)['calories'], 350);
      expect(cloud.records['food_logs/f2']!.deleted, isTrue);
    });

    test('conflict: the newer change wins on both sides', () async {
      final s = service();
      await FitStorage.addFoodLog(food('f1'));
      await s.pull(uid, firstLogin: true);
      // Another phone edits later.
      await cloud.upsertRecords(uid, [
        rec(
          'f1',
          food('f1', kcal: 500).toMap(),
          t0.add(const Duration(hours: 3)),
        ),
      ]);
      // This phone edited earlier, offline.
      clock = t0.add(const Duration(hours: 1));
      await FitStorage.addFoodLog(food('f1', kcal: 300));
      // The watcher notes the edit time at once, even offline.
      await s.stamp();
      clock = t0.add(const Duration(hours: 4));
      await s.pull(uid);
      expect(FitStorage.loadAllFoodLogs().single.calories, 500);
      // Now this phone edits again, newest of all.
      clock = t0.add(const Duration(hours: 5));
      await FitStorage.addFoodLog(food('f1', kcal: 420));
      await s.pull(uid);
      expect((cloud.records['food_logs/f1']!.payload as Map)['calories'], 420);
    });

    test(
      'photos go up with their record and come down on a new phone',
      () async {
        final s = service();
        files.files['p1.jpg'] = Uint8List.fromList([1, 2, 3]);
        await FitStorage.upsertProgressPhoto(
          ProgressPhoto(
            id: 'p1',
            dateKey: '2026-12-24',
            angle: PhotoAngle.values.first,
            fileName: 'p1.jpg',
            recordedAt: DateTime(2026, 12, 24),
          ),
        );
        await s.pull(uid, firstLogin: true);
        expect(cloud.photos['p1.jpg'], [1, 2, 3]);
        // New phone.
        await s.clearLocal();
        files.files.clear();
        await service().pull(uid, firstLogin: true);
        expect(files.files['p1.jpg'], [1, 2, 3]);
      },
    );

    test(
      'the profile picture is backed up and comes back after signing in again',
      () async {
        final pics = FakePhotos();
        CloudSyncService withAvatar() => CloudSyncService(
          backend: cloud,
          photos: files,
          avatar: pics,
          now: () => clock,
        );
        pics.files['avatar_1.jpg'] = Uint8List.fromList([7, 7]);
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(
            name: 'Anu',
            avatarFileName: 'avatar_1.jpg',
          ),
        );
        await withAvatar().pull(uid, firstLogin: true);
        expect(cloud.photos['avatar_1.jpg'], [7, 7]);
        // Signed out, picture gone from the phone; signing in brings it back.
        await withAvatar().clearLocal();
        pics.files.clear();
        final r = await withAvatar().pull(uid, firstLogin: true);
        expect(FitStorage.loadProfile().avatarFileName, 'avatar_1.jpg');
        expect(pics.files['avatar_1.jpg'], [7, 7]);
        expect(r.changedLocal, isTrue, reason: 'the screens reload');
        // A new picture replaces the old one in the cloud.
        clock = clock.add(const Duration(minutes: 5));
        pics.files['avatar_2.jpg'] = Uint8List.fromList([8]);
        await FitStorage.saveProfile(
          FitStorage.loadProfile().copyWith(avatarFileName: 'avatar_2.jpg'),
        );
        await withAvatar().push(uid);
        expect(cloud.photos['avatar_2.jpg'], [8]);
        expect(cloud.photos.containsKey('avatar_1.jpg'), isFalse);
        // Removing the picture removes it from the cloud too.
        clock = clock.add(const Duration(minutes: 5));
        await FitStorage.saveProfile(
          FitStorage.loadProfile().copyWith(clearAvatar: true),
        );
        await withAvatar().push(uid);
        expect(cloud.photos.containsKey('avatar_2.jpg'), isFalse);
      },
    );

    test('sign-out empties the phone and the sync state', () async {
      final s = service();
      await FitStorage.saveProfile(UserProfile.initial().copyWith(name: 'Anu'));
      await FitStorage.addFoodLog(food('f1'));
      await CloudSyncService.setAuthChoice('account');
      await s.pull(uid, firstLogin: true);
      await s.clearLocal();
      expect(FitStorage.loadAllFoodLogs(), isEmpty);
      expect(FitStorage.loadProfile().name, 'Athlete');
      expect(CloudSyncService.authChoice, isNull);
      expect(Hive.box<dynamic>(FitStorage.syncBoxName).isEmpty, isTrue);
      // The cloud copy is untouched.
      expect(cloud.records.keys, contains('food_logs/f1'));
    });

    test('a restore is not echoed back as local edits', () async {
      await cloud.upsertRecords(uid, [rec('f1', food('f1').toMap(), t0)]);
      final s = service();
      await s.pull(uid, firstLogin: true);
      final before = cloud.upserts;
      clock = t0.add(const Duration(hours: 1));
      expect((await s.push(uid)).uploaded, 0);
      expect(cloud.upserts, before);
    });
  });

  group('sign-in form and account card', () {
    test('email, password and phone checks', () {
      expect(AuthInput.email('anu@example.com'), isNull);
      expect(AuthInput.email('anu@'), isNotNull);
      expect(
        AuthInput.password('short', creating: true),
        'At least 8 characters',
      );
      expect(AuthInput.password('short'), isNull);
      expect(AuthInput.normalizePhone('98765 43210'), '+919876543210');
      expect(AuthInput.normalizePhone('+971 50 123 4567'), '+971501234567');
      expect(AuthInput.normalizePhone('12345'), isNull);
    });

    test('the sign-in redirect is a valid URL (no "_" in the scheme)', () {
      final uri = Uri.parse(CloudConfig.redirectUrl);
      expect(
        RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*$').hasMatch(uri.scheme),
        isTrue,
        reason: 'RFC 3986 scheme: letters, digits, + - . only',
      );
      expect(uri.host, 'login-callback');
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:scheme="${uri.scheme}"'));
      expect(
        File('ios/Runner/Info.plist').readAsStringSync(),
        contains('<string>${uri.scheme}</string>'),
      );
    });

    test('"Backed up" label', () {
      final now = DateTime(2026, 12, 24, 13);
      expect(lastSyncLabel(null, now), 'Not backed up yet');
      expect(
        lastSyncLabel(now.subtract(const Duration(seconds: 20)), now),
        'Backed up just now',
      );
      expect(
        lastSyncLabel(now.subtract(const Duration(minutes: 5)), now),
        'Backed up 5 min ago',
      );
      expect(
        lastSyncLabel(now.subtract(const Duration(hours: 3)), now),
        'Backed up 3 h ago',
      );
      expect(lastSyncLabel(DateTime(2026, 12, 1), now), 'Backed up on 1 Dec');
    });

    testWidgets('builds without keys: no account card; guest choice saved', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: AccountSettingsCard()),
          ),
        ),
      );
      expect(find.text('Account'), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(theme: AppTheme.light(), home: const AuthScreen()),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
      expect(find.text('Keep your progress safe'), findsOneWidget);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('Forgot password?'), findsOneWidget);
      await tester.tap(find.text('Create account'));
      await tester.pump();
      expect(find.text('Create your account'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'anu@');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pump();
      expect(find.text('Check the email address'), findsOneWidget);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(AuthScreen)),
      );
      await tester.tap(find.text('Continue without an account'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      expect(c.read(cloudProvider).choice, 'guest');
      expect(CloudSyncService.authChoice, 'guest');
    });
  });
}
