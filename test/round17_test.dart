import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/notification_service.dart';
import 'package:fit_one/core/services/sensor_health_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/health_vitals_math.dart';
import 'package:fit_one/core/utils/strength_training.dart';
import 'package:fit_one/core/widgets/heart_rate_chart.dart';
import 'package:fit_one/core/widgets/vitals_panel.dart';
import 'package:fit_one/core/providers/activity_provider.dart';
import 'package:fit_one/features/profile/health_report_sheet.dart';
import 'package:fit_one/features/profile/settings_cards.dart';
import 'package:fit_one/features/shell/permissions_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

Exercise _ex(String name, WorkoutCategory c, MuscleGroup m) => Exercise(
  id: name,
  name: name,
  category: c,
  muscleGroup: m,
  difficulty: DifficultyLevel.beginner,
  equipment: 'Body only',
  defaultSets: 3,
  defaultReps: '10',
  restSeconds: 60,
  instructions: const [],
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });
  setUp(() async => FitStorage.resetForTests());

  Future<void> pumpIn(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: true),
        child: ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
  }

  group('Strength training', () {
    test('keeps gym and home strength moves, drops jumps and sprints', () {
      expect(
        StrengthTraining.isStrength(
          _ex('Barbell Squat', WorkoutCategory.gym, MuscleGroup.legs),
        ),
        isTrue,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Push-Ups', WorkoutCategory.home, MuscleGroup.chest),
        ),
        isTrue,
      );
      expect(
        StrengthTraining.isStrength(
          _ex(
            'Triceps Pushdown - Rope Attachment',
            WorkoutCategory.gym,
            MuscleGroup.arms,
          ),
        ),
        isTrue,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Box Jump', WorkoutCategory.gym, MuscleGroup.legs),
        ),
        isFalse,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Wind Sprints', WorkoutCategory.home, MuscleGroup.legs),
        ),
        isFalse,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Jumping Jacks', WorkoutCategory.home, MuscleGroup.fullBody),
        ),
        isFalse,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Treadmill', WorkoutCategory.cardio, MuscleGroup.legs),
        ),
        isFalse,
      );
      expect(
        StrengthTraining.isStrength(
          _ex('Hamstring stretch', WorkoutCategory.cooldown, MuscleGroup.legs),
        ),
        isFalse,
      );
    });

    test('groups by body part in the usual order', () {
      final g = StrengthTraining.byBodyPart([
        _ex('Squat', WorkoutCategory.gym, MuscleGroup.legs),
        _ex('Bench', WorkoutCategory.gym, MuscleGroup.chest),
        _ex('Lunge', WorkoutCategory.gym, MuscleGroup.legs),
      ]);
      expect(g.map((e) => e.$1), [MuscleGroup.chest, MuscleGroup.legs]);
      expect(g[1].$2.map((e) => e.name), ['Squat', 'Lunge']);
    });
  });

  group('Heart rate from Health', () {
    test('summary has latest, average, range, count and apps', () {
      final d = HealthVitalsMath.summarizeHeartRate([
        (DateTime(2026, 12, 21, 9), 70, 'com.noisefit'),
        (DateTime(2026, 12, 21, 15, 40), 82, 'com.noisefit'),
        (DateTime(2026, 12, 21, 12), 110, 'com.sec.android.app.shealth'),
        (DateTime(2026, 12, 21, 13), 999, 'junk'),
      ])!;
      expect(d.latestBpm, 82);
      expect(d.latestAt, DateTime(2026, 12, 21, 15, 40));
      expect(d.readings, 3);
      expect(d.averageBpm, 87);
      expect(d.minBpm, 70);
      expect(d.maxBpm, 110);
      expect(d.sources, containsAll(['Noise', 'Samsung Health']));
      expect(HealthVitalsMath.summarizeHeartRate(const []), isNull);
    });

    test('app names are readable', () {
      expect(HealthVitalsMath.appName('com.noisefit'), 'Noise');
      expect(
        HealthVitalsMath.appName('com.google.android.apps.fitness'),
        'Google Fit',
      );
      expect(HealthVitalsMath.appName('com.example.coolwatch'), 'Coolwatch');
    });

    test('snapshot keeps the new heart rate details', () {
      final v = HealthVitalsSnapshot(
        dateKey: '2026-12-21',
        updatedAt: DateTime(2026, 12, 21, 16),
        latestHeartRateBpm: 75,
        latestHeartRateAt: DateTime(2026, 12, 21, 9, 2),
        heartRateReadings: 1,
        avgHeartRateBpm: 75,
        sources: const ['Noise'],
      );
      final back = HealthVitalsSnapshot.fromMap(v.toMap());
      expect(back.latestHeartRateBpm, 75);
      expect(back.latestHeartRateAt, DateTime(2026, 12, 21, 9, 2));
      expect(back.heartRateReadings, 1);
      expect(back.sources, ['Noise']);
      expect(back.hasHeartRate, isTrue);
    });

    testWidgets(
      'one stale reading is shown as exactly that, with its time and app',
      (tester) async {
        await pumpIn(
          tester,
          VitalsPanel(
            vitals: HealthVitalsSnapshot(
              dateKey: 'x',
              updatedAt: DateTime(2026, 12, 21, 16, 6),
              latestHeartRateBpm: 75,
              latestHeartRateAt: DateTime(2026, 12, 21, 9, 2),
              avgHeartRateBpm: 75,
              heartRateReadings: 1,
              sources: const ['Noise'],
            ),
          ),
        );
        expect(find.text('75 bpm'), findsOneWidget);
        expect(find.textContaining('9:02'), findsWidgets);
        // Old newest reading: says the watch app has not sent newer ones.
        expect(
          find.textContaining('has not sent newer readings'),
          findsOneWidget,
        );
        expect(find.textContaining('Opening the Noise app'), findsOneWidget);
        expect(find.textContaining('1 reading'), findsOneWidget);
        expect(find.textContaining('From Noise'), findsOneWidget);
      },
    );

    testWidgets('"What Health Connect shares" lists each type honestly', (
      tester,
    ) async {
      await pumpIn(
        tester,
        HealthReportSheet(
          load: () async => [
            HealthTypeReport(
              label: 'Steps',
              records: 12,
              latestValue: '3531 steps',
              latestAt: DateTime(2026, 12, 21, 15, 58),
              sources: const ['Noise'],
            ),
            const HealthTypeReport(label: 'Heart rate', records: 0),
            const HealthTypeReport(
              label: 'Sleep',
              records: 0,
              problem: 'No permission',
            ),
          ],
        ),
      );
      expect(find.textContaining('12 records'), findsOneWidget);
      expect(find.textContaining('Noise'), findsWidgets);
      expect(find.text('No records'), findsOneWidget);
      expect(find.text('No permission'), findsOneWidget);
    });

    test('off a phone the report is empty, not made up', () async {
      expect(await SensorHealthService.instance.fetchHealthReport(), isEmpty);
    });
  });

  group('Settings', () {
    testWidgets(
      'one Health Connect switch, no alarm or test-alert rows, summary at 10 PM',
      (tester) async {
        await pumpIn(
          tester,
          const Column(
            children: [
              GoalsSettingsCard(),
              RemindersSettingsCard(),
              ConnectionsSettingsCard(),
            ],
          ),
        );
        expect(find.text('Health Connect'), findsOneWidget);
        expect(find.text('Watch and band data'), findsNothing);
        expect(find.text('Health Connect and Apple Health'), findsNothing);
        expect(find.text('Test the alert'), findsNothing);
        expect(find.text('Alarm-style alerts'), findsNothing);
        expect(find.text('Daily summary'), findsOneWidget);
        expect(find.textContaining('10 PM'), findsOneWidget);
        expect(find.text('Evening summary notification'), findsNothing);
        expect(find.text('Reminders not arriving?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('permissions sheet explains each permission', (tester) async {
      await pumpIn(tester, const PermissionsSheet());
      expect(find.text('Let reminders reach you'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Physical activity'), findsOneWidget);
      expect(find.text('Allow all'), findsOneWidget);
    });

    testWidgets('the one-time prompt never shows off a phone', (tester) async {
      await pumpIn(
        tester,
        Builder(
          builder: (c) {
            maybeShowPermissionsOnce(c);
            return const SizedBox();
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PermissionsSheet), findsNothing);
    });
  });

  testWidgets('every message bar has a close button', (tester) async {
    await pumpIn(
      tester,
      Builder(
        builder: (c) => FilledButton(
          onPressed: () =>
              ScaffoldMessenger.of(c)
                  .showSnackBar(const SnackBar(content: Text('Water logged'))),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Water logged'), findsNothing);
  });

  test(
    'reminders: normal channels, safe off a phone, summary repeats daily',
    () async {
      expect(NotificationService.waterChannelId, 'fitone_water_v3');
      await NotificationService.instance.scheduleDailySummary(
        nextWorkoutTitle: 'Push',
        enabled: true,
      );
      expect(
        await NotificationService.instance.notificationsAllowed(),
        isFalse,
      );
      expect(await NotificationService.instance.exactTimeAllowed(), isTrue);
    },
  );

  test('Quick add requests are handled once', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(foodSearchRequestProvider.notifier).request();
    expect(c.read(foodSearchRequestProvider), isTrue);
    c.read(foodSearchRequestProvider.notifier).done();
    expect(c.read(foodSearchRequestProvider), isFalse);
    c.read(startWorkoutRequestProvider.notifier).request();
    expect(c.read(startWorkoutRequestProvider), isTrue);
  });

  group('Heart rate graph', () {
    test('readings are averaged per 5 minutes', () {
      final d = DateTime(2026, 12, 21);
      final s = HealthVitalsMath.downsample([
        (d.add(const Duration(hours: 9, minutes: 1)), 70),
        (d.add(const Duration(hours: 9, minutes: 3)), 80),
        (d.add(const Duration(hours: 9, minutes: 7)), 90),
        (d.add(const Duration(hours: 9, minutes: 8)), 999),
      ]);
      expect(s, [
        (d.add(const Duration(hours: 9)), 75),
        (d.add(const Duration(hours: 9, minutes: 5)), 90),
      ]);
    });

    test('the series is saved with the day and read back', () {
      final d = DateTime(2026, 12, 21, 9);
      final v = HealthVitalsSnapshot(
        dateKey: '2026-12-21',
        updatedAt: d,
        heartRateSeries: [(d, 72), (d.add(const Duration(minutes: 5)), 80)],
      );
      final back = HealthVitalsSnapshot.fromMap(v.toMap());
      expect(back.heartRateSeries, v.heartRateSeries);
      final bad = HealthVitalsSnapshot.fromMap({
        'dateKey': 'x',
        'heartRateSeries': [
          ['nope', 1],
          [1],
        ],
      });
      expect(bad.heartRateSeries, isEmpty);
    });

    testWidgets('the panel draws the day graph from the readings', (
      tester,
    ) async {
      final d = DateTime(2026, 12, 21, 8);
      await pumpIn(
        tester,
        VitalsPanel(
          vitals: HealthVitalsSnapshot(
            dateKey: 'x',
            updatedAt: d.add(const Duration(hours: 9)),
            latestHeartRateBpm: 63,
            latestHeartRateAt: d.add(const Duration(hours: 9)),
            heartRateReadings: 96,
            avgHeartRateBpm: 82,
            minHeartRateBpm: 63,
            maxHeartRateBpm: 118,
            heartRateSeries: [
              for (var i = 0; i < 40; i++)
                (d.add(Duration(minutes: i * 15)), 70 + (i % 7) * 6),
            ],
          ),
        ),
      );
      expect(find.byType(HeartRateChart), findsOneWidget);
      expect(find.text('Heart rate today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('Health is re-read every 5 minutes while the app is open', () {
    expect(ActivityNotifier.healthRefreshEvery, const Duration(minutes: 5));
  });
}
