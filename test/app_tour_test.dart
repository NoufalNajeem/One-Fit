import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/cloud_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/features/profile/settings_cards.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:fit_one/features/tour/app_tour.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    // An asset load started in an earlier test never finishes in this one
    // (the bundle caches the future): start clean.
    rootBundle.clear();
    await FitStorage.resetForTests();
    await FitStorage.saveProfile(
      UserProfile.initial().copyWith(
        name: 'Anu Mathew',
        onboardingComplete: true,
      ),
    );
    // Not a first run: the shell won't open the permissions sheet.
    await FitStorage.savePermissionsPrompted();
  });

  test('steps: welcome, Today, Nutrition, Workouts, Profile, done', () {
    final s = AppTour.steps('Anu Mathew');
    expect(s.first.title, 'Welcome to Fit One, Anu');
    expect(AppTour.steps('Athlete').first.title, 'Welcome to Fit One');
    expect(s.map((e) => e.tab).toSet(), {0, 1, 2, 3});
    // Every section, and Cycle when that tab shows.
    expect(
      s.map((e) => e.target).whereType<String>(),
      containsAll([
        'today_summary',
        'nutrition_add',
        'nutrition_calculator',
        'workouts_plan',
        'workouts_routines',
        'workouts_start',
        'workouts_exercises',
        'workouts_history',
        'profile_progress',
        'profile_recomp',
        'profile_settings',
        'profile_guide',
      ]),
    );
    expect(s.any((e) => e.tab == 4), isFalse);
    final withCycle = AppTour.steps('Anu', cycle: true);
    expect(withCycle.where((e) => e.tab == 4).single.target, 'cycle_ring');
    expect(
      s.map((e) => e.target).whereType<String>(),
      containsAll(['today_water', 'nutrition_search', 'nutrition_diet', 'kai']),
    );
    expect(s.last.target, isNull);
    for (final step in s) {
      expect(step.body.contains('\u2014'), isFalse);
    }
  });

  Future<ProviderContainer> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 860),
          disableAnimations: true,
        ),
        child: ProviderScope(
          child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return ProviderScope.containerOf(tester.element(find.byType(AppShell)));
  }

  // Frames plus real time, so assets (the exercise list) finish loading.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('walks every tab with a spotlight, then remembers it is done', (
    tester,
  ) async {
    final c = await pumpShell(tester);
    AppTour.start(
      tester.element(find.byType(AppShell)),
      name: 'Anu Mathew',
      selectTab: (t) => c.read(navTabProvider.notifier).select(t),
    );
    await settle(tester);
    expect(find.text('Welcome to Fit One, Anu'), findsOneWidget);
    expect(
      find.text('1 of ${AppTour.steps('Anu Mathew').length}'),
      findsOneWidget,
    );
    expect(find.text('Skip tour'), findsOneWidget);

    final steps = AppTour.steps('Anu Mathew');
    for (var i = 1; i < steps.length; i++) {
      await tester.tap(find.text(i == 1 ? 'Show me' : 'Next'));
      await settle(tester);
      // "Settings" is also the tab's own label.
      expect(find.text(steps[i].title), findsWidgets, reason: steps[i].title);
      if (steps[i].tab != null) {
        expect(c.read(navTabProvider), steps[i].tab, reason: steps[i].title);
      }
      final id = steps[i].target;
      if (id != null) {
        expect(
          AppTour.keyFor(id).currentContext,
          isNotNull,
          reason: 'target $id is on screen',
        );
      }
    }
    expect(find.text('Back'), findsOneWidget);
    await tester.tap(find.text('Start using Fit One'));
    await settle(tester);
    expect(AppTour.isShowing, isFalse);
    expect(FitStorage.loadTourDone(), isTrue);
    expect(c.read(navTabProvider), 0);
  });

  testWidgets('Skip ends it at once; auto-start only on the first run', (
    tester,
  ) async {
    final c = await pumpShell(tester);
    final ctx = tester.element(find.byType(AppShell));
    void select(int t) => c.read(navTabProvider.notifier).select(t);

    appTourAutoStart = true;
    AppTour.maybeStart(ctx, firstRun: false, name: 'Anu', selectTab: select);
    expect(AppTour.isShowing, isFalse);
    AppTour.maybeStart(ctx, firstRun: true, name: 'Anu', selectTab: select);
    expect(AppTour.isShowing, isTrue);
    await settle(tester);
    await tester.tap(find.text('Skip tour'));
    await settle(tester);
    expect(AppTour.isShowing, isFalse);
    expect(FitStorage.loadTourDone(), isTrue);
    // Done: never again by itself.
    AppTour.maybeStart(ctx, firstRun: true, name: 'Anu', selectTab: select);
    expect(AppTour.isShowing, isFalse);
    appTourAutoStart = false;
  });

  testWidgets('Guide has "Take the app tour"; Account card with cloud on', (
    tester,
  ) async {
    final c = await pumpShell(tester);
    c.read(navTabProvider.notifier).select(3);
    await settle(tester);
    await tester.tap(find.text('Guide'));
    await settle(tester);
    expect(find.text('Take the app tour'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [cloudEnabledProvider.overrideWithValue(true)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: AccountSettingsCard()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Back up your data'), findsOneWidget);
    expect(find.text('Sign in or create account'), findsOneWidget);
  });

  testWidgets(
    'from Profile > Guide with animations on, every step works (the bug: it '
    'stopped after the first)',
    (tester) async {
      await tester.runAsync(() async {
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(
            name: 'Anu',
            sex: BiologicalSex.female,
            onboardingComplete: true,
          ),
        );
        await FitStorage.saveCycleAutoOnDone();
      });
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Animations on, as on a phone.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(400, 860)),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      Future<void> run([int n = 12]) async {
        for (var i = 0; i < n; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await run();
      final c = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await tester.runAsync(
        () => c
            .read(cycleProvider.notifier)
            .updateSettings(const CycleSettings(enabled: true)),
      );
      await run();
      c.read(navTabProvider.notifier).select(3);
      await run();
      await tester.tap(find.text('Guide'));
      await run();
      await tester.tap(find.text('Take the app tour'));
      await run();
      final steps = AppTour.steps('Anu', cycle: true);
      for (var i = 0; i < steps.length; i++) {
        expect(
          find.text('${i + 1} of ${steps.length}'),
          findsOneWidget,
          reason: steps[i].title,
        );
        final id = steps[i].target;
        if (id != null) {
          expect(AppTour.keyFor(id).currentContext, isNotNull, reason: id);
        }
        if (steps[i].tab != null) {
          expect(c.read(navTabProvider), steps[i].tab, reason: steps[i].title);
        }
        final label = i == 0
            ? 'Show me'
            : (i == steps.length - 1 ? 'Start using Fit One' : 'Next');
        final button = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(FilledButton),
          ),
        );
        expect(button.onPressed, isNotNull, reason: 'step ${i + 1} not stuck');
        await tester.tap(find.text(label));
        await run();
      }
      expect(AppTour.isShowing, isFalse);
      expect(c.read(navTabProvider), 0);
      expect(tester.takeException(), isNull);
    },
  );
}
