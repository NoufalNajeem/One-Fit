import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/progress_photo_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/recomp/progress_photos_screen.dart';
import 'package:fit_one/features/recomp/recomp_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// 1x1 transparent PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeSource implements PhotoSource {
  _FakeSource(this.path);
  String? path;
  bool fail = false;
  PhotoOrigin? lastOrigin;

  @override
  Future<String?> pick(PhotoOrigin origin) async {
    lastOrigin = origin;
    if (fail) throw Exception('camera unavailable');
    return path;
  }
}

late Directory _tmp;
late _FakeSource _source;

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(420, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        photoSourceProvider.overrideWithValue(_source),
        photoStoreProvider.overrideWithValue(
          ProgressPhotoStore(
            baseDir: () async => Directory('${_tmp.path}/store'),
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.dark(), home: home),
    ),
  );
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pumpAndSettle();
}

/// Waits (in real time) for slow file IO started by a tap, then settles UI.
Future<void> _waitUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 50 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
    _tmp = Directory.systemTemp.createTempSync('fit_one_photos_');
    final src = File('${_tmp.path}/picked.png')..writeAsBytesSync(_png);
    _source = _FakeSource(src.path);
  });

  tearDown(() {
    if (_tmp.existsSync()) _tmp.deleteSync(recursive: true);
  });

  test('models round-trip through maps', () {
    final photo = ProgressPhoto(
      id: 'p1',
      dateKey: '2026-10-01',
      angle: PhotoAngle.side,
      fileName: 'p1.jpg',
      recordedAt: DateTime(2026, 10, 1, 8),
    );
    final back = ProgressPhoto.fromMap(photo.toMap());
    expect(back.angle, PhotoAngle.side);
    expect(back.fileName, 'p1.jpg');

    final profile = UserProfile.initial().copyWith(
      measurementReminderEnabled: true,
    );
    expect(
      UserProfile.fromMap(profile.toMap()).measurementReminderEnabled,
      isTrue,
    );
    expect(
      UserProfile.fromMap(UserProfile.initial().toMap())
          .measurementReminderEnabled,
      isFalse,
    );
  });

  testWidgets('adding a photo copies the file and saves its metadata', (
    tester,
  ) async {
    final container = await _pump(tester, const ProgressPhotosScreen());
    expect(find.text('No front photos yet'), findsOneWidget);

    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(find.text('Add progress photo'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Side'));
    await tester.pump();
    await tester.tap(find.text('Choose from gallery'));
    await _waitUntil(
      tester,
      () => container.read(progressPhotosProvider).isNotEmpty,
    );

    expect(_source.lastOrigin, PhotoOrigin.gallery);
    final photos = container.read(progressPhotosProvider);
    expect(photos, hasLength(1));
    expect(photos.single.angle, PhotoAngle.side);
    final stored = File('${_tmp.path}/store/${photos.single.fileName}');
    expect(stored.existsSync(), isTrue);
    expect(find.text('Side photo saved'), findsOneWidget);
    // Persisted for the next launch.
    expect(FitStorage.loadProgressPhotos(), hasLength(1));
  });

  testWidgets('cancelling the picker adds nothing and shows no error', (
    tester,
  ) async {
    _source.path = null;
    final container = await _pump(tester, const ProgressPhotosScreen());
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take photo'));
    await _settle(tester);

    expect(_source.lastOrigin, PhotoOrigin.camera);
    expect(container.read(progressPhotosProvider), isEmpty);
    expect(find.textContaining('Could not add'), findsNothing);
  });

  testWidgets('a failing picker shows a helpful message', (tester) async {
    _source.fail = true;
    final container = await _pump(tester, const ProgressPhotosScreen());
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take photo'));
    await _settle(tester);

    expect(container.read(progressPhotosProvider), isEmpty);
    expect(find.textContaining('Could not add the photo'), findsOneWidget);
  });

  testWidgets('deleting a photo removes the file and the record', (
    tester,
  ) async {
    final container = await _pump(tester, const ProgressPhotosScreen());
    final result = await tester.runAsync(
      () => container
          .read(progressPhotosProvider.notifier)
          .add(angle: PhotoAngle.front, origin: PhotoOrigin.gallery),
    );
    expect(result, AddPhotoResult.added);
    final photo = container.read(progressPhotosProvider).single;
    final file = File('${_tmp.path}/store/${photo.fileName}');
    expect(file.existsSync(), isTrue);

    await tester.runAsync(
      () => container.read(progressPhotosProvider.notifier).remove(photo),
    );
    await tester.pump();
    expect(container.read(progressPhotosProvider), isEmpty);
    expect(file.existsSync(), isFalse);
    expect(FitStorage.loadProgressPhotos(), isEmpty);
  });

  testWidgets('compare screen shows weight and waist near each photo date', (
    tester,
  ) async {
    final container = await _pump(tester, const ProgressPhotosScreen());
    final notifier = container.read(progressPhotosProvider.notifier);
    await tester.runAsync(() async {
      await notifier.add(angle: PhotoAngle.front, origin: PhotoOrigin.gallery);
      await notifier.add(angle: PhotoAngle.front, origin: PhotoOrigin.gallery);
    });
    final photos = container.read(progressPhotosProvider);
    expect(photos, hasLength(2));

    final first = photos.first;
    await tester.runAsync(() async {
      await FitStorage.upsertWeightEntry(
        WeightEntry(
          dateKey: first.dateKey,
          weightKg: 66.4,
          recordedAt: first.recordedAt,
        ),
      );
      await FitStorage.upsertBodyMeasurement(
        BodyMeasurement(
          dateKey: first.dateKey,
          recordedAt: first.recordedAt,
          waistCm: 91.5,
        ),
      );
    });
    container.invalidate(weightEntriesProvider);
    container.invalidate(bodyMeasurementsProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: PhotoCompareScreen(before: photos.first, after: photos.last),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    expect(find.textContaining('waist 91.5 cm'), findsWidgets);
    expect(find.text('Taken on the same day.'), findsOneWidget);
  });

  testWidgets('delete all data also clears measurements and photos', (
    tester,
  ) async {
    final container = await _pump(tester, const RecompScreen());
    await tester.runAsync(() async {
      await container.read(bodyMeasurementsProvider.notifier).save(waistCm: 90);
      await container
          .read(progressPhotosProvider.notifier)
          .add(angle: PhotoAngle.back, origin: PhotoOrigin.gallery);
    });
    final photo = container.read(progressPhotosProvider).single;
    final file = File('${_tmp.path}/store/${photo.fileName}');
    expect(file.existsSync(), isTrue);

    await tester.runAsync(
      () => container.read(userProfileProvider.notifier).deleteAllData(),
    );
    expect(container.read(bodyMeasurementsProvider), isEmpty);
    expect(container.read(progressPhotosProvider), isEmpty);
    expect(file.existsSync(), isFalse);
  });

  testWidgets('weekly reminder switch saves to the profile', (tester) async {
    final container = await _pump(tester, const RecompScreen());
    expect(
      container.read(userProfileProvider).measurementReminderEnabled,
      isFalse,
    );
    await tester.scrollUntilVisible(find.text('Weekly check-in reminder'), 300);
    await tester.tap(find.text('Weekly check-in reminder'));
    await _settle(tester);
    expect(
      container.read(userProfileProvider).measurementReminderEnabled,
      isTrue,
    );
  });
}
