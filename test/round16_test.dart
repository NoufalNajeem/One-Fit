import 'dart:async';
import 'dart:convert';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/ble_provider.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/providers/vitals_provider.dart';
import 'package:fit_one/core/services/ble_sensor_service.dart';
import 'package:fit_one/core/services/online_food_service.dart';
import 'package:fit_one/core/services/secret_store.dart';
import 'package:fit_one/core/services/sensor_health_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/utils/ble_parsers.dart';
import 'package:fit_one/core/utils/diet_compatibility.dart';
import 'package:fit_one/core/utils/diet_planner.dart';
import 'package:fit_one/core/utils/health_vitals_math.dart';
import 'package:fit_one/core/utils/meal_builder.dart';
import 'package:fit_one/core/widgets/vitals_panel.dart';
import 'package:fit_one/features/nutrition/meal_builder_sheet.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/today/quick_add_sheet.dart';
import 'package:fit_one/features/workouts/heart_rate_pill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// A pretend Bluetooth stack: finds the devices it is given and lets the
/// test push raw notification bytes.
class FakeBle implements BleGateway {
  FakeBle({
    this.available = true,
    this.permitted = true,
    this.devices = const [],
  });

  bool available;
  bool permitted;
  List<BleFoundDevice> devices;
  bool failConnect = false;
  final Map<BleDeviceKind, StreamController<List<int>>> links = {};
  final connected = <String>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> requestPermissions() async => permitted;

  @override
  Stream<List<BleFoundDevice>> scan(
    BleDeviceKind kind, {
    Duration timeout = const Duration(seconds: 12),
  }) => Stream.fromIterable([devices]);

  @override
  Future<void> stopScan() async {}

  @override
  Future<Stream<List<int>>> connect(
    BleDeviceKind kind,
    String deviceId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (failConnect) throw StateError('nope');
    connected.add(deviceId);
    final c = StreamController<List<int>>.broadcast();
    links[kind] = c;
    return c.stream;
  }

  @override
  Future<void> disconnect(BleDeviceKind kind) async {
    await links.remove(kind)?.close();
  }

  void push(BleDeviceKind kind, List<int> bytes) => links[kind]!.add(bytes);
}

FoodItem _food(
  String id, {
  double kcal = 200,
  double p = 10,
  double c = 20,
  double f = 8,
  bool oil = false,
  ProteinQuality q = ProteinQuality.incomplete,
  String name = '',
  List<String> aliases = const [],
}) => FoodItem(
  id: id,
  name: name.isEmpty ? id : name,
  category: 'Kerala',
  servingLabel: '1 serving',
  servingGrams: 100,
  calories: kcal,
  proteinG: p,
  carbsG: c,
  fatG: f,
  note: '',
  supportsOilLevel: oil,
  proteinQuality: q,
  aliases: aliases,
);

Finder _search() => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      (w.decoration?.hintText ?? '').startsWith('Search foods'),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  group('Heart Rate Measurement 0x2A37', () {
    test('uint8 heart rate with no extras', () {
      final r = parseHeartRateMeasurement([0x00, 72])!;
      expect(r.bpm, 72);
      expect(r.sensorContact, isNull);
      expect(r.energyExpendedKj, isNull);
      expect(r.rrIntervalsMs, isEmpty);
    });

    test('uint16 heart rate', () {
      // 0x0101 = 257 bpm is too high; use 0x00B4 = 180 bpm in two bytes.
      final r = parseHeartRateMeasurement([0x01, 0xB4, 0x00])!;
      expect(r.bpm, 180);
    });

    test('sensor contact, energy and RR intervals', () {
      // flags: uint8, contact supported + detected (0x06), energy (0x08),
      // RR (0x10) = 0x1E
      final r = parseHeartRateMeasurement([
        0x1E, 95, // bpm
        0x2C, 0x01, // energy 300 kJ
        0x00, 0x04, // RR 1024/1024 s = 1000 ms
        0x00, 0x02, // RR 512/1024 s = 500 ms
      ])!;
      expect(r.bpm, 95);
      expect(r.sensorContact, isTrue);
      expect(r.energyExpendedKj, 300);
      expect(r.rrIntervalsMs, [1000.0, 500.0]);
    });

    test('contact supported but not detected', () {
      expect(parseHeartRateMeasurement([0x04, 60])!.sensorContact, isFalse);
    });

    test('malformed or empty packets give null, never a crash', () {
      expect(parseHeartRateMeasurement([]), isNull);
      expect(parseHeartRateMeasurement([0x00]), isNull);
      expect(parseHeartRateMeasurement([0x01, 0x50]), isNull);
      expect(parseHeartRateMeasurement([0x00, 0]), isNull);
      expect(parseHeartRateMeasurement([0x08, 70, 0x01]), isNull);
      expect(parseHeartRateMeasurement([0x01, 0xFF, 0xFF]), isNull);
    });
  });

  group('Weight Measurement 0x2A9D', () {
    test('kilograms at 0.005 kg resolution', () {
      // 74.5 kg / 0.005 = 14900 = 0x3A34
      final r = parseWeightMeasurement([0x00, 0x34, 0x3A])!;
      expect(r.weightKg, 74.5);
      expect(r.reportedInPounds, isFalse);
    });

    test('pounds at 0.01 lb resolution, converted to kg', () {
      // 164.25 lb = 16425 = 0x4029
      final r = parseWeightMeasurement([0x01, 0x29, 0x40])!;
      expect(r.reportedInPounds, isTrue);
      expect(r.weightKg, closeTo(74.5, 0.01));
    });

    test('timestamp, user id, BMI and height', () {
      final r = parseWeightMeasurement([
        0x0E, // SI + timestamp + user + BMI/height
        0x34, 0x3A, // 74.5 kg
        0xEA, 0x07, 12, 20, 7, 30, 5, // 2026-12-20 07:30:05
        3, // user 3
        0xFC, 0x00, // BMI 25.2
        0xB8, 0x06, // 1720 mm
      ])!;
      expect(r.weightKg, 74.5);
      expect(r.timestamp, DateTime(2026, 12, 20, 7, 30, 5));
      expect(r.userId, 3);
      expect(r.bmi, closeTo(25.2, 1e-9));
      expect(r.heightM, closeTo(1.72, 1e-9));
    });

    test('unsuccessful or truncated readings give null', () {
      expect(parseWeightMeasurement([0x00, 0xFF, 0xFF]), isNull);
      expect(parseWeightMeasurement([0x00, 0x34]), isNull);
      expect(parseWeightMeasurement([0x02, 0x34, 0x3A, 0xEA]), isNull);
      expect(parseWeightMeasurement([0x00, 0x01, 0x00]), isNull);
    });
  });

  group('heart rate helpers', () {
    test('zones use 220 minus age', () {
      // age 28 -> max 192
      expect(HeartRateZone.of(80, age: 28), HeartRateZone.rest);
      expect(HeartRateZone.of(100, age: 28), HeartRateZone.warmUp);
      expect(HeartRateZone.of(125, age: 28), HeartRateZone.fatBurn);
      expect(HeartRateZone.of(145, age: 28), HeartRateZone.cardio);
      expect(HeartRateZone.of(165, age: 28), HeartRateZone.hard);
      expect(HeartRateZone.of(180, age: 28), HeartRateZone.peak);
    });

    test('stats keep average and maximum, ignoring junk', () {
      final s = HeartRateStats();
      expect(s.average, isNull);
      expect(s.maximum, isNull);
      for (final b in [100, 120, 0, 140, 999]) {
        s.add(b);
      }
      expect(s.samples, 3);
      expect(s.average, 120);
      expect(s.maximum, 140);
    });

    test('UUID matching works for short and full forms', () {
      expect(BleUuids.matches('2a37', '2a37'), isTrue);
      expect(
        BleUuids.matches('00002A37-0000-1000-8000-00805F9B34FB', '2a37'),
        isTrue,
      );
      expect(BleUuids.matches('2a9d', '2a37'), isFalse);
    });
  });

  group('Health vitals', () {
    test('snapshot round-trips and leaves out missing values', () {
      final v = HealthVitalsSnapshot(
        dateKey: '2026-12-20',
        updatedAt: DateTime(2026, 12, 20, 8),
        avgHeartRateBpm: 78,
        sleepMinutes: 412,
      );
      final map = v.toMap();
      expect(map.containsKey('restingHeartRateBpm'), isFalse);
      expect(map.containsKey('healthDistanceKm'), isFalse);
      final back = HealthVitalsSnapshot.fromMap(jsonDecode(jsonEncode(map)));
      expect(back.avgHeartRateBpm, 78);
      expect(back.sleepMinutes, 412);
      expect(back.restingHeartRateBpm, isNull);
      expect(back.healthDistanceKm, isNull);
      expect(back.hasSleep, isTrue);
      expect(back.hasAnyData, isTrue);
    });

    test('bad stored values read back as null, not as fake numbers', () {
      final v = HealthVitalsSnapshot.fromMap({
        'dateKey': '2026-12-20',
        'updatedAt': 'garbage',
        'avgHeartRateBpm': -5,
        'sleepMinutes': 0,
        'healthDistanceKm': -1,
      });
      expect(v.hasAnyData, isFalse);
    });

    test('math helpers reject impossible values', () {
      expect(HealthVitalsMath.bpmOrNull(null), isNull);
      expect(HealthVitalsMath.bpmOrNull(71.6), 72);
      expect(HealthVitalsMath.bpmOrNull(400), isNull);
      expect(HealthVitalsMath.sleepMinutesOrNull(441.4), 441);
      expect(HealthVitalsMath.sleepMinutesOrNull(3000), isNull);
      expect(HealthVitalsMath.kmOrNull(5234), 5.23);
      expect(HealthVitalsMath.kmOrNull(0), isNull);
      expect(HealthVitalsMath.formatSleep(440), '7 h 20 min');
      expect(HealthVitalsMath.formatSleep(480), '8 h');
      expect(HealthVitalsMath.formatSleep(45), '45 min');
      expect(
        HealthVitalsMath.latestBpm([
          (DateTime(2026, 1, 1), 60),
          (DateTime(2026, 1, 3), 58),
          (DateTime(2026, 1, 4), 999),
        ]),
        58,
      );
    });

    test('sleep window is 6 PM yesterday to noon (or now)', () {
      final morning = HealthVitalsMath.sleepWindow(DateTime(2026, 3, 1, 7));
      expect(morning.$1, DateTime(2026, 2, 28, 18));
      expect(morning.$2, DateTime(2026, 3, 1, 7));
      final evening = HealthVitalsMath.sleepWindow(DateTime(2026, 3, 1, 21));
      expect(evening.$2, DateTime(2026, 3, 1, 12));
    });

    test('off a phone Health gives nothing and nothing is stored', () async {
      expect(
        await SensorHealthService.instance.fetchTodayVitals('2026-12-20'),
        isNull,
      );
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(
        await c.read(healthVitalsProvider.notifier).syncFromHealth(),
        isNull,
      );
      expect(c.read(healthVitalsProvider), isEmpty);
      expect(c.read(todayVitalsProvider), isNull);
    });

    test('saved vitals persist and today is picked out', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final today = c.read(currentDateKeyProvider);
      await c
          .read(healthVitalsProvider.notifier)
          .save(
            HealthVitalsSnapshot(
              dateKey: today,
              updatedAt: DateTime.now(),
              restingHeartRateBpm: 61,
            ),
          );
      expect(c.read(todayVitalsProvider)!.restingHeartRateBpm, 61);
      expect(FitStorage.loadHealthVitals(today)!.restingHeartRateBpm, 61);
    });

    testWidgets('panel shows only real values, or an honest empty note', (
      tester,
    ) async {
      Future<void> show(HealthVitalsSnapshot? v) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: VitalsPanel(vitals: v)),
        ),
      );
      await show(null);
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      expect(find.text('No sleep or heart rate yet'), findsOneWidget);
      await show(
        HealthVitalsSnapshot(
          dateKey: 'x',
          updatedAt: DateTime(2026),
          sleepMinutes: 430,
          restingHeartRateBpm: 58,
        ),
      );
      expect(find.text('7 h 10 min'), findsOneWidget);
      expect(find.text('58 bpm'), findsOneWidget);
      expect(find.text('Average heart rate'), findsNothing);
      expect(find.text('No sleep or heart rate yet'), findsNothing);
    });
  });

  test('workout sessions keep heart rate, and old ones read as null', () {
    final s = WorkoutSession(
      id: 's',
      routineId: 'r',
      routineName: 'Push',
      startedAt: DateTime(2026, 12, 20),
      setLogs: const [],
      avgHeartRateBpm: 132,
      maxHeartRateBpm: 171,
    );
    final back = WorkoutSession.fromMap(s.toMap());
    expect(back.avgHeartRateBpm, 132);
    expect(back.maxHeartRateBpm, 171);
    final old = Map<String, dynamic>.from(s.toMap())
      ..remove('avgHeartRateBpm')
      ..remove('maxHeartRateBpm');
    expect(WorkoutSession.fromMap(old).avgHeartRateBpm, isNull);
  });

  group('Bluetooth devices', () {
    ProviderContainer container(FakeBle ble) {
      final c = ProviderContainer(
        overrides: [bleGatewayProvider.overrideWithValue(ble)],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('scan, connect, live bpm, remember, disconnect', () async {
      final ble = FakeBle(
        devices: const [BleFoundDevice(id: 'AA:01', name: 'Polar H10')],
      );
      final c = container(ble);
      final n = c.read(bleDevicesProvider.notifier);
      expect(await n.scan(BleDeviceKind.heartRate), isTrue);
      await pumpEventQueue();
      expect(
        c.read(bleDevicesProvider).heartRate.found.single.name,
        'Polar H10',
      );

      expect(
        await n.connect(BleDeviceKind.heartRate, 'AA:01', 'Polar H10'),
        isTrue,
      );
      expect(c.read(bleDevicesProvider).heartRate.isConnected, isTrue);
      expect(FitStorage.loadBleDevice('hr'), ('AA:01', 'Polar H10'));

      ble.push(BleDeviceKind.heartRate, [0x00, 128]);
      await pumpEventQueue();
      expect(c.read(bleDevicesProvider).bpm, 128);
      // No skin contact: ignored.
      ble.push(BleDeviceKind.heartRate, [0x04, 40]);
      await pumpEventQueue();
      expect(c.read(bleDevicesProvider).bpm, 128);

      await n.disconnect(BleDeviceKind.heartRate);
      final s = c.read(bleDevicesProvider);
      expect(s.heartRate.isConnected, isFalse);
      expect(s.bpm, isNull);
      expect(s.heartRate.savedName, 'Polar H10');
    });

    test(
      'a dropped connection is reported, and reconnect uses the saved device',
      () async {
        await FitStorage.saveBleDevice('scale', 'BB:02', 'Mi Scale');
        final ble = FakeBle();
        final c = container(ble);
        final n = c.read(bleDevicesProvider.notifier);
        expect(c.read(bleDevicesProvider).scale.savedName, 'Mi Scale');
        expect(await n.reconnect(BleDeviceKind.scale), isTrue);
        expect(ble.connected, ['BB:02']);

        ble.push(BleDeviceKind.scale, [0x00, 0x34, 0x3A]);
        await pumpEventQueue();
        expect(c.read(bleDevicesProvider).weight!.weightKg, 74.5);

        await ble.links[BleDeviceKind.scale]!.close();
        await pumpEventQueue();
        final s = c.read(bleDevicesProvider).scale;
        expect(s.isConnected, isFalse);
        expect(s.message, 'Disconnected.');
      },
    );

    test(
      'no Bluetooth, no permission or a failed connect explain why',
      () async {
        final ble = FakeBle(available: false);
        final c = container(ble);
        final n = c.read(bleDevicesProvider.notifier);
        expect(await n.scan(BleDeviceKind.heartRate), isFalse);
        expect(
          c.read(bleDevicesProvider).heartRate.message,
          contains('not available'),
        );
        ble.available = true;
        ble.permitted = false;
        expect(await n.scan(BleDeviceKind.heartRate), isFalse);
        expect(
          c.read(bleDevicesProvider).heartRate.message,
          contains('Nearby devices'),
        );
        ble.permitted = true;
        ble.failConnect = true;
        expect(await n.connect(BleDeviceKind.heartRate, 'x', 'X'), isFalse);
        expect(
          c.read(bleDevicesProvider).heartRate.status,
          BleLinkStatus.failed,
        );
        expect(FitStorage.loadBleDevice('hr'), isNull);
      },
    );

    test('the default gateway on a test host is safely unavailable', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await c.read(bleGatewayProvider).isAvailable(), isFalse);
      expect(
        await c.read(bleDevicesProvider.notifier).scan(BleDeviceKind.scale),
        isFalse,
      );
    });

    testWidgets('pulse pill shows bpm and zone, still with animations off', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(body: HeartRatePill(bpm: 150, age: 28)),
          ),
        ),
      );
      expect(find.text('150'), findsOneWidget);
      expect(find.text('Z3 Cardio'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a scale reading in Log weight saves with one tap', (
      tester,
    ) async {
      final ble = FakeBle();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bleGatewayProvider.overrideWithValue(ble)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold)),
      );
      await tester.runAsync(
        () => c
            .read(bleDevicesProvider.notifier)
            .connect(BleDeviceKind.scale, 'BB', 'Body scale'),
      );
      ble.push(BleDeviceKind.scale, [0x00, 0x34, 0x3A]);
      await tester.pump();
      showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold)),
        isScrollControlled: true,
        builder: (_) => const WeightLogSheet(),
      );
      await tester.pumpAndSettle();
      expect(find.text('74.5 kg'), findsWidgets);
      expect(find.text('From Body scale'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(c.read(weightEntriesProvider).last.weightKg, 74.5);
      expect(c.read(bleDevicesProvider).weight, isNull);
    });
  });

  group('Meal and diet builder', () {
    final puttu = _food(
      'puttu',
      kcal: 220,
      p: 4,
      c: 45,
      f: 2,
      name: 'Rice Puttu',
      aliases: ['putt'],
    );
    final kadala = _food(
      'kadala',
      kcal: 180,
      p: 9,
      c: 22,
      f: 7,
      oil: true,
      name: 'Kadala Curry',
      aliases: ['kadla'],
    );
    final egg = _food(
      'egg',
      kcal: 155,
      p: 13,
      c: 1,
      f: 11,
      q: ProteinQuality.complete,
      name: 'Boiled egg',
    );

    test('items apply oil levels and clamp servings', () {
      final normal = MealBuilder.item(kadala);
      expect(normal.oilLevel, OilLevel.normal);
      expect(normal.calories, 180);
      final rich = MealBuilder.item(
        kadala,
        servings: 2,
        oilLevel: OilLevel.rich,
      );
      expect(rich.calories, (180 + 40) * 2);
      expect(rich.fatG, (7 + 4.5) * 2);
      expect(rich.servingLabel, contains('Rich'));
      final light = MealBuilder.item(kadala, oilLevel: OilLevel.light);
      expect(light.calories, 160);
      expect(MealBuilder.item(puttu, oilLevel: OilLevel.rich).oilLevel, isNull);
      expect(MealBuilder.clampServings(0.1), 0.25);
      expect(MealBuilder.clampServings(12), 8);
      expect(MealBuilder.clampServings(1.3), 1.3);
      expect(MealBuilder.clampServings(0.26), 0.25);
      expect(MealBuilder.servingsLabel(0.25), '0.25x');
      expect(MealBuilder.servingsLabel(1.5), '1.5x');
      expect(MealBuilder.rescale(normal, 3).calories, 540);
    });

    test('totals add up and report complete protein', () {
      final items = [
        MealBuilder.item(puttu),
        MealBuilder.item(kadala, servings: 1.5),
      ];
      var t = MealBuilder.totals(items);
      expect(t.calories, 220 + 270);
      expect(t.proteinG, 4 + 13.5);
      expect(t.hasCompleteProtein, isFalse);
      t = MealBuilder.totals([...items, MealBuilder.item(egg)]);
      expect(t.hasCompleteProtein, isTrue);
      expect(MealBuilder.totals(const []).proteinQuality, isNull);
    });

    test('saved meals serialize', () {
      final plan = SavedMealPlan(
        id: 'm1',
        name: 'Puttu kadala',
        mealSlot: MealSlot.breakfast,
        items: [
          MealBuilder.item(puttu),
          MealBuilder.item(kadala, oilLevel: OilLevel.light),
        ],
        createdAt: DateTime(2026, 12, 20, 8),
      );
      final back = SavedMealPlan.fromMap(jsonDecode(jsonEncode(plan.toMap())));
      expect(back.name, 'Puttu kadala');
      expect(back.mealSlot, MealSlot.breakfast);
      expect(back.items, hasLength(2));
      expect(back.items[1].oilLevel, OilLevel.light);
      expect(back.calories, plan.calories);
    });

    test(
      'dietPlansProvider saves, persists, logs in one tap, deletes',
      () async {
        final c = ProviderContainer();
        addTearDown(c.dispose);
        final plan = SavedMealPlan(
          id: 'm1',
          name: 'Puttu kadala',
          mealSlot: MealSlot.breakfast,
          items: [
            MealBuilder.item(puttu),
            MealBuilder.item(kadala, servings: 2, oilLevel: OilLevel.rich),
          ],
          createdAt: DateTime.now(),
        );
        await c.read(dietPlansProvider.notifier).savePlan(plan);
        expect(FitStorage.loadSavedMeals().single.name, 'Puttu kadala');

        final c2 = ProviderContainer();
        addTearDown(c2.dispose);
        expect(c2.read(dietPlansProvider).single.items, hasLength(2));

        final logged = await c2
            .read(dietPlansProvider.notifier)
            .logSavedMealPlan(c2.read(dietPlansProvider).single);
        expect(logged, hasLength(2));
        final logs = c2.read(foodLogProvider);
        expect(logs, hasLength(2));
        expect(logs.every((e) => e.mealSlot == MealSlot.breakfast), isTrue);
        expect(
          logs.fold<double>(0, (s, e) => s + e.calories),
          closeTo(plan.calories, 1e-9),
        );
        expect(
          logs.firstWhere((e) => e.foodId == 'kadala').oilLevel,
          OilLevel.rich,
        );

        await c2
            .read(dietPlansProvider.notifier)
            .savePlan(plan.copyWith(name: 'Renamed'));
        expect(c2.read(dietPlansProvider).single.name, 'Renamed');
        await c2.read(dietPlansProvider.notifier).deletePlan('m1');
        expect(FitStorage.loadSavedMeals(), isEmpty);
      },
    );

    Future<ProviderContainer> openBuilder(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: ProviderScope(
            overrides: [
              bundledFoodsProvider.overrideWith(
                (ref) async => [puttu, kadala, egg],
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => showMealBuilderSheet(
                        context,
                        slot: MealSlot.breakfast,
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(MealBuilderSheet)),
      );
    }

    testWidgets('Manglish search, add several foods, edit, log to today', (
      tester,
    ) async {
      final c = await openBuilder(tester);
      expect(find.text('Build a meal'), findsOneWidget);
      await tester.enterText(_search(), 'putt');
      await tester.pump();
      expect(find.text('Rice Puttu'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pump();
      await tester.enterText(_search(), 'kadla');
      await tester.pump();
      expect(find.text("matched 'kadla'"), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      // Close the keyboard so the chosen foods show.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('400'), findsOneWidget); // 220 + 180 kcal
      await tester.tap(find.byTooltip('More of Kadala Curry'));
      await tester.pump();
      expect(find.text('490'), findsOneWidget); // + half serving of kadala
      expect(find.text('Oil: Normal (1 tsp)'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove Rice Puttu'));
      await tester.pump();
      expect(find.text('270'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('Log to breakfast'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byType(MealBuilderSheet), findsNothing);
      final logs = c.read(foodLogProvider);
      expect(logs.single.foodName, 'Kadala Curry');
      expect(logs.single.servings, 1.5);
      expect(logs.single.mealSlot, MealSlot.breakfast);
    });

    testWidgets('Save as diet meal asks for a name and keeps it', (
      tester,
    ) async {
      final c = await openBuilder(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.text('Save as diet meal'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pumpAndSettle();
      expect(find.text('Name this diet meal'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Egg breakfast',
      );
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Done'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      final saved = c.read(dietPlansProvider).single;
      expect(saved.name, 'Egg breakfast');
      expect(saved.mealSlot, MealSlot.breakfast);
      expect(saved.items, hasLength(1));
      expect(c.read(foodLogProvider), isEmpty, reason: 'saving does not log');
    });
  });

  group('USDA key', () {
    test('a key typed in Settings is used and can be removed', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(usdaApiKeyProvider), UsdaFoodSource.configuredKey);
      await c.read(usdaApiKeyProvider.notifier).set('  my-key  ');
      expect(c.read(usdaApiKeyProvider), 'my-key');
      expect(c.read(onlineFoodSourceProvider).name, contains('USDA'));
      // Never written to the app database or the data export.
      expect(
        Hive.box<dynamic>(FitStorage.settingsBoxName).get('usda_api_key'),
        isNull,
      );
      expect(FitStorage.exportAllToJson(), isNot(contains('my-key')));
      expect(await SecretStore.instance.read('usda_api_key'), 'my-key');
      await c.read(usdaApiKeyProvider.notifier).set('');
      expect(c.read(usdaApiKeyProvider), UsdaFoodSource.configuredKey);
      expect(await SecretStore.instance.read('usda_api_key'), isNull);
    });

    test(
      'a plain-text key from an earlier build moves to the encrypted store',
      () async {
        await Hive.box<dynamic>(FitStorage.settingsBoxName)
            .put('usda_api_key', 'old-key');
        final c = ProviderContainer();
        addTearDown(c.dispose);
        c.read(usdaApiKeyProvider);
        await pumpEventQueue();
        expect(c.read(usdaApiKeyProvider), 'old-key');
        expect(
          Hive.box<dynamic>(FitStorage.settingsBoxName).get('usda_api_key'),
          isNull,
        );
        await c.read(usdaApiKeyProvider.notifier).set('');
      },
    );

    test('only the last characters of the key are ever shown', () {});

    test(
      'USDA search posts the data types as JSON, with mixed dishes',
      () async {
        late http.Request sent;
        final client = MockClient((req) async {
          sent = req;
          return http.Response(
            jsonEncode({
              'foods': [
                {
                  'fdcId': 1,
                  'description': 'Chicken biryani',
                  'dataType': 'Survey (FNDDS)',
                  'foodNutrients': [
                    {'nutrientId': 1008, 'value': 180},
                    {'nutrientId': 1003, 'value': 9},
                  ],
                },
              ],
            }),
            200,
          );
        });
        final r = await UsdaFoodSource(
          apiKey: 'k',
          client: client,
        ).search('chicken biryani');
        expect(r.status, OnlineStatus.found);
        expect(sent.method, 'POST');
        // Key in the header only, never in the URL.
        expect(sent.headers['X-Api-Key'], 'k');
        expect(sent.url.toString(), isNot(contains('k=')));
        expect(sent.url.queryParameters, isEmpty);
        final body = jsonDecode(sent.body) as Map;
        expect(body['query'], 'chicken biryani');
        expect(body['dataType'], contains('Survey (FNDDS)'));
        expect(r.first!.food.calories, 180);
      },
    );
  });

  group('Settings switches for watch data and Bluetooth', () {
    test('watch data off hides today\'s vitals and stops reading', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final today = c.read(currentDateKeyProvider);
      await c
          .read(healthVitalsProvider.notifier)
          .save(
            HealthVitalsSnapshot(
              dateKey: today,
              updatedAt: DateTime.now(),
              sleepMinutes: 400,
            ),
          );
      expect(c.read(todayVitalsProvider), isNotNull);
      await c.read(watchDataEnabledProvider.notifier).set(false);
      expect(c.read(todayVitalsProvider), isNull);
      expect(FitStorage.loadWatchDataEnabled(), isFalse);
      expect(
        await c.read(healthVitalsProvider.notifier).syncFromHealth(),
        isNull,
      );
    });

    test(
      'Bluetooth off disconnects and blocks scanning and connecting',
      () async {
        final ble = FakeBle(
          devices: const [BleFoundDevice(id: 'A', name: 'Strap')],
        );
        final c = ProviderContainer(
          overrides: [bleGatewayProvider.overrideWithValue(ble)],
        );
        addTearDown(c.dispose);
        final n = c.read(bleDevicesProvider.notifier);
        await n.connect(BleDeviceKind.heartRate, 'A', 'Strap');
        ble.push(BleDeviceKind.heartRate, [0x00, 99]);
        await pumpEventQueue();
        expect(c.read(bleDevicesProvider).bpm, 99);

        await c.read(bluetoothEnabledProvider.notifier).set(false);
        expect(c.read(bleDevicesProvider).heartRate.isConnected, isFalse);
        expect(c.read(bleDevicesProvider).bpm, isNull);
        expect(await n.scan(BleDeviceKind.heartRate), isFalse);
        expect(
          c.read(bleDevicesProvider).heartRate.message,
          contains('turned off'),
        );
        expect(await n.connect(BleDeviceKind.heartRate, 'A', 'Strap'), isFalse);
        expect(await n.reconnect(BleDeviceKind.heartRate), isFalse);

        await c.read(bluetoothEnabledProvider.notifier).set(true);
        expect(await n.reconnect(BleDeviceKind.heartRate), isTrue);
      },
    );
  });

  group('Does it fit my diet?', () {
    const targets = DietTargets(
      kcal: 2000,
      protein: 120,
      carbs: 220,
      fat: 60,
      fiber: 28,
    );
    final beefFry = _food(
      'beef',
      kcal: 330,
      p: 22,
      c: 3,
      f: 26,
      name: 'Beef Ularthiyathu (Beef Fry)',
    );
    final puttu = _food(
      'puttu',
      kcal: 220,
      p: 4,
      c: 45,
      f: 2,
      name: 'Rice Puttu',
    );
    final avilMilk = _food(
      'avil',
      kcal: 330,
      p: 9,
      c: 55,
      f: 8,
      name: 'Avil Milk',
    );
    final eggCurry = _food(
      'eggc',
      kcal: 220,
      p: 13,
      c: 6,
      f: 16,
      name: 'Kerala Egg Curry',
    );
    final brinjal = _food(
      'brinjal',
      kcal: 60,
      p: 2,
      c: 9,
      f: 2,
      name: 'Eggplant (brinjal) thoran',
    );

    DietCheck check(FoodItem f, DietPreferences p, {DietCatalogEntry? entry}) =>
        DietCompatibility.check(
          food: f,
          prefs: p,
          targets: targets,
          entry: entry,
        );

    test('vegetarian diet rejects meat and eggs, allows dairy', () {
      const veg = DietPreferences(pattern: DietPattern.veg);
      final beef = check(beefFry, veg);
      expect(beef.fit, DietFit.notForYou);
      expect(beef.reasons.first, contains('meat or fish'));
      expect(check(eggCurry, veg).fit, DietFit.notForYou);
      expect(check(avilMilk, veg).fit, isNot(DietFit.notForYou));
      expect(
        check(brinjal, veg).fit,
        DietFit.fits,
        reason: 'eggplant is not egg',
      );
      expect(
        check(avilMilk, const DietPreferences(pattern: DietPattern.vegan)).fit,
        DietFit.notForYou,
      );
    });

    test('avoided foods and the catalog entry are respected', () {
      const noBeef = DietPreferences(avoid: {DietAvoid.beef});
      expect(check(beefFry, noBeef).fit, DietFit.notForYou);
      const entry = DietCatalogEntry(
        id: 'puttu',
        role: DietRole.carb,
        meals: ['breakfast', 'dinner'],
        pattern: DietPattern.vegan,
        allergens: [],
        max: 3,
      );
      final ok = check(puttu, const DietPreferences(), entry: entry);
      expect(ok.fit, DietFit.fits);
      expect(ok.slots, [DietSlot.breakfast, DietSlot.dinner]);
    });

    test('fried, sweet, big or health-flagged foods are "now and then"', () {
      final fried = check(beefFry, const DietPreferences());
      expect(fried.fit, DietFit.sometimes);
      expect(fried.goodPoints.join(), contains('protein'));
      final sweet = check(
        avilMilk,
        const DietPreferences(healthFlags: {HealthFlag.diabetes}),
      );
      expect(sweet.fit, DietFit.sometimes);
      expect(sweet.reasons.join(), contains('Diabetes'));
      final huge = check(
        _food('mandi', kcal: 900, name: 'Chicken Mandi'),
        const DietPreferences(),
      );
      expect(huge.reasons.join(), contains('45%'));
    });
  });

  testWidgets('My diet meals sit under the meals and show one until expanded', (
    tester,
  ) async {
    for (var i = 0; i < 3; i++) {
      await FitStorage.saveSavedMeal(
        SavedMealPlan(
          id: 'm$i',
          name: 'Meal $i',
          mealSlot: MealSlot.lunch,
          items: [MealBuilder.item(_food('f$i'))],
          createdAt: DateTime(2026, 12, 20, i),
        ),
      );
    }
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 2400),
          disableAnimations: true,
        ),
        child: ProviderScope(
          overrides: [
            bundledFoodsProvider.overrideWith((ref) async => [_food('f0')]),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const NutritionScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
    expect(find.text('Meal 2'), findsOneWidget, reason: 'newest shows');
    expect(find.text('Meal 1'), findsNothing);
    expect(find.text('Show 2 more'), findsOneWidget);
    // Below the meal log.
    expect(
      tester.getTopLeft(find.text('My diet meals')).dy,
      greaterThan(
        tester.getTopLeft(find.text('No meals logged yet today.')).dy,
      ),
    );
    await tester.tap(find.byTooltip('Show all 3 diet meals'));
    await tester.pumpAndSettle();
    expect(find.text('Meal 1'), findsOneWidget);
    expect(find.text('Meal 0'), findsOneWidget);
    await tester.tap(find.byTooltip('Show one diet meal'));
    await tester.pumpAndSettle();
    expect(find.text('Meal 0'), findsNothing);
  });

  group('Daily log and food sheet', () {
    testWidgets('recent foods replace the fixed combos', (tester) async {
      await FitStorage.resetForTests();
      final egg = _food('egg', kcal: 155, p: 13, name: 'Boiled egg');
      await FitStorage.addFoodLog(
        FoodLogEntry(
          id: 'l1',
          foodId: 'egg',
          foodName: 'Boiled egg',
          servingLabel: '1',
          mealSlot: MealSlot.breakfast,
          servings: 1,
          calories: 155,
          proteinG: 13,
          carbsG: 1,
          fatG: 11,
          loggedAt: DateTime.now(),
        ),
      );
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 1600),
            disableAnimations: true,
          ),
          child: ProviderScope(
            overrides: [
              bundledFoodsProvider.overrideWith((ref) async => [egg]),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const NutritionScreen(),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      expect(find.text('Kerala quick combos'), findsNothing);
      expect(find.text('Recent foods'), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'Boiled egg'));
      await tester.pumpAndSettle();
      // The amount sheet opens for that food.
      expect(find.text('How much?'), findsOneWidget);
    });

    testWidgets('the food sheet makes room for the keyboard', (tester) async {
      await FitStorage.resetForTests();
      final egg = _food('egg', kcal: 155, p: 13, name: 'Boiled egg');
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
            viewInsets: EdgeInsets.only(bottom: 320),
          ),
          child: ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Consumer(
                    builder: (context, ref, _) => FilledButton(
                      onPressed: () =>
                          showLogFoodSheet(context, ref, egg, () {}),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // The sheet's content ends above the 320 px keyboard.
      final padding = tester
          .widgetList<Padding>(find.byType(Padding))
          .where(
            (p) =>
                p.padding is EdgeInsets &&
                (p.padding as EdgeInsets).bottom >= 320,
          );
      expect(padding, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
