import 'helpers/name_helpers.dart';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/profile_edit.dart';
import 'package:fit_one/features/profile/edit_profile_screen.dart';
import 'package:fit_one/features/profile/profile_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

UserProfile _profile({
  String name = 'Noufal',
  double weight = 74,
  double height = 172,
  int age = 28,
  ActivityLevel activity = ActivityLevel.moderate,
  GoalType goal = GoalType.lose,
  GoalPace pace = GoalPace.mild,
  double? goalKg = 70,
  int adj = 0,
  BiologicalSex sex = BiologicalSex.male,
}) => UserProfile(
  name: name,
  birthYear: DateTime.now().year - age,
  sex: sex,
  heightCm: height,
  weightKg: weight,
  activityLevel: activity,
  goalType: goal,
  goalPace: pace,
  goalWeightKg: goalKg,
  calorieAdjustmentKcal: adj,
  onboardingComplete: true,
);

void main() {
  group('ProfileEdit rules', () {
    test('rejects out-of-range height and weight', () {
      expect(ProfileEdit.validate(_profile(height: 90)), isNotNull);
      expect(ProfileEdit.validate(_profile(weight: 20)), isNotNull);
      expect(ProfileEdit.validate(_profile()), isNull);
    });

    test('rejects a goal weight that points the wrong way', () {
      expect(ProfileEdit.validate(_profile(goalKg: 80)), isNotNull);
      expect(
        ProfileEdit.validate(_profile(goal: GoalType.gain, goalKg: 70)),
        isNotNull,
      );
    });

    test('blank name becomes Athlete, names are trimmed', () {
      final o = _profile();
      expect(ProfileEdit.normalise(o, o.copyWith(name: '  ')).name, 'Athlete');
      expect(ProfileEdit.normalise(o, o.copyWith(name: ' Asha ')).name, 'Asha');
    });

    test('changing weight, height, goal or pace drops the weekly tweak', () {
      final o = _profile(adj: -150);
      expect(
        ProfileEdit.normalise(o, o.copyWith()).calorieAdjustmentKcal,
        -150,
      );
      expect(
        ProfileEdit.normalise(
          o,
          o.copyWith(weightKg: 72),
        ).calorieAdjustmentKcal,
        0,
      );
      expect(
        ProfileEdit.normalise(
          o,
          o.copyWith(heightCm: 175),
        ).calorieAdjustmentKcal,
        0,
      );
      expect(
        ProfileEdit.normalise(
          o,
          o.copyWith(goalPace: GoalPace.moderate),
        ).calorieAdjustmentKcal,
        0,
      );
    });

    test('name, age, sex or activity changes keep the tweak', () {
      final o = _profile(adj: -150);
      final n = ProfileEdit.normalise(
        o,
        o.copyWith(name: 'X', activityLevel: ActivityLevel.veryActive),
      );
      expect(n.calorieAdjustmentKcal, -150);
    });

    test('maintenance clears the goal weight', () {
      final o = _profile();
      final n = ProfileEdit.normalise(
        o,
        o.copyWith(goalType: GoalType.maintain),
      );
      expect(n.goalWeightKg, isNull);
    });

    test('switching lose to gain gets a goal weight above current weight', () {
      final o = _profile();
      final n = ProfileEdit.normalise(
        o,
        o.copyWith(goalType: GoalType.gain, goalWeightKg: 70),
      );
      expect(n.goalWeightKg, greaterThan(n.weightKg));
    });

    test('a goal weight that stops making sense is replaced', () {
      final o = _profile(weight: 74, goalKg: 70);
      // Weight drops to 69: goal 70 is no longer below it.
      final n = ProfileEdit.normalise(o, o.copyWith(weightKg: 69));
      expect(n.goalWeightKg, lessThan(69));
    });

    test('a valid goal weight is kept', () {
      final o = _profile();
      final n = ProfileEdit.normalise(o, o.copyWith(weightKg: 73));
      expect(n.goalWeightKg, 70);
    });

    test('changed() sees every editable field', () {
      final o = _profile();
      expect(ProfileEdit.changed(o, o.copyWith()), isFalse);
      for (final c in <UserProfile>[
        o.copyWith(name: 'B'),
        o.copyWith(sex: BiologicalSex.female),
        o.copyWith(birthYear: o.birthYear - 1),
        o.copyWith(heightCm: 173),
        o.copyWith(weightKg: 75),
        o.copyWith(activityLevel: ActivityLevel.veryActive),
        o.copyWith(goalType: GoalType.gain),
        o.copyWith(goalPace: GoalPace.moderate),
        o.copyWith(goalWeightKg: 69),
        o.copyWith(unitSystem: UnitSystem.imperial),
      ]) {
        expect(ProfileEdit.changed(o, c), isTrue);
      }
    });

    test('every derived number follows the profile', () {
      final a = HealthCalculators.buildNutritionPlan(_profile());
      final heavier = HealthCalculators.buildNutritionPlan(
        _profile(weight: 90),
      );
      final active = HealthCalculators.buildNutritionPlan(
        _profile(activity: ActivityLevel.athlete),
      );
      expect(heavier.bmr, greaterThan(a.bmr));
      expect(heavier.waterGoalMl, greaterThanOrEqualTo(a.waterGoalMl));
      expect(active.tdee, greaterThan(a.tdee));
    });
  });

  group('Edit screen', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });
    setUp(() async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(_profile(adj: -150));
    });

    Future<ProviderContainer> pump(
      WidgetTester tester,
      Widget home, {
      Size size = const Size(390, 3000),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.dark(), home: home),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
    }

    FilledButton saveButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save changes'),
    );

    testWidgets('Profile has one edit button, and no repeat in Settings', (
      tester,
    ) async {
      await pump(tester, const ProfileScreen());
      expect(find.byTooltip('Edit your details'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      // The pencil is the only way in; Settings has no second entry.
      expect(find.text('Edit your details'), findsNothing);
      expect(find.byTooltip('Edit your details'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit your details'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);
    });

    testWidgets('Save is off until something changes', (tester) async {
      await pump(tester, const EditProfileScreen());
      expect(saveButton(tester).onPressed, isNull);
      await setName(tester, 'Name', 'Noufal N');
      await tester.pump();
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets(
      'saving new details updates calculations, header and weight trend',
      (tester) async {
        final c = await pump(tester, const ProfileScreen());
        final before = c.read(nutritionPlanProvider);
        expect(find.text('Noufal'), findsWidgets);

        await tester.tap(find.byTooltip('Edit your details'));
        await tester.pumpAndSettle();
        await setName(tester, 'Name', 'Noufal Najeem');
        // Weight 74 -> 76 (4 x 0.5 kg), height 172 -> 175.
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.byTooltip('Increase Weight'));
          await tester.pump();
        }
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byTooltip('Increase Height'));
          await tester.pump();
        }
        await tester.tap(find.text('Very active').first);
        await tester.pumpAndSettle();
        // Live preview shows the change before saving.
        expect(find.textContaining('kcal compared with now'), findsOneWidget);
        // Nothing saved yet.
        expect(c.read(userProfileProvider).weightKg, 74);

        await tester.ensureVisible(find.text('Save changes'));
        await tester.tap(find.text('Save changes'));
        // Not settled: the message bar counts down 3 s and then goes.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }

        final p = c.read(userProfileProvider);
        expect(p.name, 'Noufal Najeem');
        expect(p.weightKg, 76);
        expect(p.heightCm, 175);
        expect(p.activityLevel, ActivityLevel.veryActive);
        expect(
          p.calorieAdjustmentKcal,
          0,
          reason: 'old weekly tweak is dropped',
        );
        // Calculations moved at once.
        final after = c.read(nutritionPlanProvider);
        expect(after.targetCalories, isNot(before.targetCalories));
        expect(after.bmr, greaterThan(before.bmr));
        // Stored for the next launch.
        expect(FitStorage.loadProfile().weightKg, 76);
        // Weight trend gets today's entry.
        final today = c.read(currentDateKeyProvider);
        expect(
          c
              .read(weightEntriesProvider)
              .where((e) => e.dateKey == today)
              .single
              .weightKg,
          76,
        );
        // Header shows the new name and numbers.
        expect(find.text('Noufal Najeem'), findsWidgets);
        expect(find.textContaining('175 cm'), findsOneWidget);
        expect(
          find.textContaining('Saved. Your target is now'),
          findsOneWidget,
        );
      },
    );

    testWidgets('changing only the name keeps weight history untouched', (
      tester,
    ) async {
      final c = await pump(tester, const EditProfileScreen());
      await setName(tester, 'Name', 'Asha');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await settle(tester);
      expect(c.read(userProfileProvider).name, 'Asha');
      expect(c.read(weightEntriesProvider), isEmpty);
      expect(c.read(userProfileProvider).calorieAdjustmentKcal, -150);
    });

    testWidgets('switching goal to maintain removes goal weight and pace', (
      tester,
    ) async {
      final c = await pump(tester, const EditProfileScreen());
      expect(find.text('Goal weight'), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Maintain'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Maintain'));
      await tester.pumpAndSettle();
      expect(find.text('Goal weight'), findsNothing);
      expect(find.text('Pace'), findsNothing);
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await settle(tester);
      final p = c.read(userProfileProvider);
      expect(p.goalType, GoalType.maintain);
      expect(p.goalWeightKg, isNull);
    });

    testWidgets('lowering weight past the goal moves the goal weight with it', (
      tester,
    ) async {
      final c = await pump(tester, const EditProfileScreen());
      // 74 -> 68 kg, below the old 70 kg goal.
      for (var i = 0; i < 12; i++) {
        await tester.tap(find.byTooltip('Decrease Weight'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(saveButton(tester).onPressed, isNotNull);
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await settle(tester);
      final p = c.read(userProfileProvider);
      expect(p.weightKg, 68);
      expect(p.goalWeightKg, isNotNull);
      expect(p.goalWeightKg!, lessThan(68));
    });

    testWidgets('imperial units show lb and ft and save in kg', (tester) async {
      final c = await pump(tester, const EditProfileScreen());
      await tester.tap(find.text('Imperial'));
      await tester.pumpAndSettle();
      expect(find.textContaining('lb'), findsWidgets);
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await settle(tester);
      final p = c.read(userProfileProvider);
      expect(p.unitSystem, UnitSystem.imperial);
      expect(p.weightKg, 74);
    });

    testWidgets('fits 320 dp at 2x text without overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, const EditProfileScreen(), size: const Size(320, 700));
      expect(tester.takeException(), isNull);
    });

    testWidgets('meets tap-size and label guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const EditProfileScreen());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
