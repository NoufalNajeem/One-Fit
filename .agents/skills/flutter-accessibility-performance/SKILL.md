---
name: flutter-accessibility-performance
description: >-
  Quality floor for every Fit One screen: semantics for custom-painted rings/charts,
  contrast, text scaling, 48dp tap targets, focus/keyboard, accessibility guideline
  tests, plus Flutter performance rules (const, rebuild scoping with Riverpod select,
  lazy lists, RepaintBoundary, image caching, startup cost) and profiling steps. Use
  when building any widget, reviewing a screen, or fixing jank or slow startup.
---

# Flutter Accessibility & Performance (Fit One)

## Accessibility

### Semantics for custom visuals
`CustomPaint` rings, wave fills and fl_chart charts are invisible to screen readers by default.

```dart
Semantics(
  label: 'Steps',
  value: '${fmt.format(steps)} of ${fmt.format(goal)}, ${(ratio * 100).round()} percent',
  child: ExcludeSemantics(child: ProgressRing(...)),
)
```

- Charts: wrap in `Semantics(label: 'Weight, last 30 days', value: 'From 82.4 to 80.9 kg, down 1.5 kg')`
  summarizing the trend; optionally offer a "View as list" toggle.
- Icon-only buttons: `IconButton(tooltip: 'Add water', ...)` (tooltip doubles as semantics label).
- Group label+value cards with `MergeSemantics` so they read as one item.
- Live updates (rest timer, steps): announce sparingly; use `SemanticsService.announce` (or `sendAnnouncement`
  on newer SDKs) only on milestones (timer done), not every tick.
- Decorative images/icons: `excludeFromSemantics: true` or `ExcludeSemantics`.

### Visual
- Contrast ≥ 4.5:1 body text, ≥ 3:1 large text (≥ 24px, or ≥ 18.5px bold) and UI graphics. See palette notes in
  `fit-one-design-system` (orange text only via `accentText`, `onPrimary` is near-black).
- Never convey state by color alone: pair colors with icons/text (e.g. trend arrow + "−1.5 kg").
- Support text scaling up to 2.0: avoid fixed heights on text containers; use `FittedBox(fit: BoxFit.scaleDown)`
  for ring center values; let tiles grow (`minHeight`, not `height`).
- Tap targets ≥ 48×48dp (`materialTapTargetSize: MaterialTapTargetSize.padded` default; don't shrink).
- Respect reduced motion (`MediaQuery.disableAnimationsOf`).
- Dark and light themes both pass contrast.

### Testing accessibility (add to widget tests of each screen)

```dart
testWidgets('Today screen meets a11y guidelines', (tester) async {
  final handle = tester.ensureSemantics();
  await tester.pumpWidget(testApp(const TodayScreen()));
  await tester.pump(const Duration(seconds: 2));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  handle.dispose();
});
```

## Performance

### Build & rebuild
- `const` constructors everywhere possible (`prefer_const_constructors` lint).
- Scope Riverpod rebuilds: `ref.watch(profileProvider.select((p) => p.stepGoal))` instead of watching the whole object.
  Split big screens into small `ConsumerWidget`s so a water log doesn't rebuild the workout card.
- Never do heavy work in `build()`: precompute in notifiers (aggregations, chart spots, formatted series).
- Extract widgets into classes, not helper methods returning widgets, so Flutter can skip unchanged subtrees.

### Lists & scrolling
- `ListView.builder` / `SliverList.builder` for any list that can grow (food logs, history).
- Use `CustomScrollView` + slivers for the dashboard (header, ring, grid, list) instead of nested scroll views.
- Avoid `shrinkWrap: true` on long lists inside scroll views.

### Painting
- `RepaintBoundary` around animated custom painters, charts, confetti.
- Avoid `Opacity`, `ClipPath`, `BackdropFilter` and `saveLayer`-heavy effects in animated or scrolling content.
- Precache large images (`precacheImage`) and size them (`cacheWidth`) to their display size.

### Startup & storage
- Initialize Hive and open only the boxes needed for the first screen before `runApp`; open the rest lazily.
- Don't block startup on Health/permission/sensor calls; start them after the first frame
  (`WidgetsBinding.instance.addPostFrameCallback`) and guard with try/catch (AGENTS.md rule 2).
- Keep Hive writes off the critical animation path; they're fast but batch high-frequency sensor data (e.g. persist step snapshots every few minutes, not every event).

### Sensors & battery
- Throttle accelerometer processing (sample with `samplingPeriod: SensorInterval.normalInterval` and window the data);
  cancel subscriptions when the feature is disabled or the app is paused (`AppLifecycleListener`).

### Profiling workflow
1. `flutter run --profile` on a real Android device (debug mode jank is not meaningful).
2. DevTools → Performance: look for frames > 16ms; enable "Track widget rebuilds".
3. Fix the top offender, re-measure. Check the Today screen first launch, tab switches and long food lists.
