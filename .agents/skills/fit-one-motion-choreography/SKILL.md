---
name: fit-one-motion-choreography
description: >-
  Motion system and ready-to-adapt recipes for Fit One: duration/easing tokens, the
  "one hero moment per screen" rule, animated progress rings, count-up numbers, the
  CustomPainter water wave, flutter_animate and flutter_staggered_animations usage,
  page/route transitions, haptics, goal celebrations with confetti, reduced-motion
  support, 60fps performance rules, and how to test animated widgets without
  pumpAndSettle timeouts. Use whenever adding, changing or debugging any animation.
---

# Fit One Motion Choreography

Motion in Fit One has three jobs only: **show progress changing**, **confirm an action**, and
**celebrate a goal**. Anything else is noise. Visual tokens come from `fit-one-design-system`.

## 1. Motion tokens (`lib/core/theme/app_motion.dart`)

```dart
abstract final class Motion {
  // Durations
  static const tap = Duration(milliseconds: 120);      // press feedback
  static const short = Duration(milliseconds: 200);    // chips, toggles, icon swaps
  static const medium = Duration(milliseconds: 350);   // cards, sheets, tab content
  static const long = Duration(milliseconds: 600);     // screen entrance hero
  static const progress = Duration(milliseconds: 1200); // rings / bars filling
  static const stagger = Duration(milliseconds: 50);    // between list items (cap at 8 items)

  // Material 3 easing
  static const emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
  static const emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0); // things entering
  static const emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15); // things leaving
  static const standard = Cubic(0.2, 0.0, 0.0, 1.0);
}
```

Rules: entering = decelerate, leaving = accelerate (and ~30% shorter), progress fills =
`Curves.easeOutCubic`, celebrations may use `Curves.elasticOut` (only there).

## 2. Choreography rules

1. **One orchestrated hero moment per screen.** On Today: rings sweep from 0 → value while the
   center number counts up; the metric tiles then stagger in once (≤ 8 items, 50ms apart). Nothing else animates on load.
2. **Animate on first appearance only.** Do not replay entrance animations on every rebuild or tab switch.
   Use `AnimationLimiter` (staggered) or keep a `bool _played` / `Animate(autoPlay:)` guard. For tab bodies kept alive
   (`IndexedStack`), entrance plays only once per session.
3. **Data changes animate from old value to new value**, not from zero (implicit animations do this for free).
4. **Response within 100ms of a tap**: scale-down press + haptic, then the result.
5. **Never block input** with animation; the user can always tap through.
6. **No infinite animations** except the water wave while visible and a subtle pulse on an active rest timer.
   Stop them when off-screen or when the app is paused.

## 3. Recipes

### 3.1 Animated progress ring (implicit, animates between values)

```dart
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.progress, required this.color,
      required this.trackColor, this.stroke = 14, this.size = 220, this.child});
  final double progress; // 0..1+, values >1 show an overflow lap
  final Color color, trackColor;
  final double stroke, size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progress.clamp(0, 2)),
      duration: reduce ? Duration.zero : Motion.progress,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(value, color, trackColor, stroke),
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
      child: child, // passed through: not rebuilt every frame
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);
  final double value, stroke; final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base..color = track);
    if (value <= 0) return;
    final sweep = 2 * math.pi * value.clamp(0.0, 1.0);
    final shader = SweepGradient(
      startAngle: 0, endAngle: 2 * math.pi,
      colors: [color.withValues(alpha: 0.75), color],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, base..shader = shader);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}
```

Wrap the ring in `RepaintBoundary` so its per-frame repaint doesn't repaint the whole dashboard.

### 3.2 Count-up number (tabular figures, no jitter)

```dart
TweenAnimationBuilder<double>(
  tween: Tween(end: steps.toDouble()),
  duration: Motion.progress,
  curve: Curves.easeOutCubic,
  builder: (_, v, __) => Text(
    NumberFormat.decimalPattern().format(v.round()),
    style: context.text.displayLarge?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()]),
  ),
)
```

Pair with `Semantics(value: '8,432 steps', child: ExcludeSemantics(child: ...))` so screen readers
announce the final value once, not every frame.

### 3.3 Water bottle fill with a living wave (explicit controller)

```dart
class WaterFill extends StatefulWidget {
  const WaterFill({super.key, required this.level, required this.color});
  final double level; // 0..1
  final Color color;
  @override
  State<WaterFill> createState() => _WaterFillState();
}

class _WaterFillState extends State<WaterFill> with SingleTickerProviderStateMixin {
  late final AnimationController _wave =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect reduced motion; TickerMode stops it automatically when off-screen in a Navigator/IndexedStack.
    if (MediaQuery.disableAnimationsOf(context)) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
  }

  @override
  void dispose() { _wave.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.level.clamp(0, 1)),
        duration: Motion.long,
        curve: Motion.emphasizedDecelerate,
        builder: (_, level, __) => AnimatedBuilder(
          animation: _wave,
          builder: (_, __) => CustomPaint(
            painter: _WavePainter(level: level, phase: _wave.value, color: widget.color),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.level, required this.phase, required this.color});
  final double level, phase; final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final baseY = size.height * (1 - level);
    final amp = level == 0 || level == 1 ? 0.0 : 6.0;
    Path wave(double shift) {
      final p = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 2) {
        p.lineTo(x, baseY + math.sin((x / size.width * 2 * math.pi) + (phase + shift) * 2 * math.pi) * amp);
      }
      return p..lineTo(size.width, size.height)..close();
    }
    canvas.drawPath(wave(0.5), Paint()..color = color.withValues(alpha: 0.35)); // back wave
    canvas.drawPath(wave(0), Paint()..color = color);                         // front wave
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.level != level || o.phase != phase || o.color != color;
}
```

Clip it to a bottle shape with `ClipPath` (custom `CustomClipper<Path>`) or a rounded `ClipRRect`.

### 3.4 flutter_animate conventions

```dart
// Entrance for the single hero element
widget.animate().fadeIn(duration: Motion.medium, curve: Motion.emphasizedDecelerate)
      .slideY(begin: 0.06, end: 0, duration: Motion.medium, curve: Motion.emphasizedDecelerate);

// Value-change emphasis: small pop when a log is added (triggered by a changing key/target)
Icon(LucideIcons.droplet).animate(target: justLogged ? 1 : 0)
    .scaleXY(end: 1.15, duration: Motion.tap).then().scaleXY(end: 1 / 1.15);

// Skeleton shimmer while loading
SkeletonBox().animate(onPlay: (c) => c.repeat()).shimmer(duration: 1200.ms);
```

- Slide distances small (4–8% / 12–24dp). Big flying elements look cheap.
- In `main()` (debug only) `Animate.restartOnHotReload = true;` is handy.

### 3.5 Staggered lists (flutter_staggered_animations)

```dart
AnimationLimiter(
  child: ListView.builder(
    itemCount: meals.length,
    itemBuilder: (context, i) => AnimationConfiguration.staggeredList(
      position: i,
      duration: Motion.medium,
      delay: Motion.stagger,
      child: SlideAnimation(
        verticalOffset: 24,
        curve: Motion.emphasizedDecelerate,
        child: FadeInAnimation(child: MealTile(meal: meals[i])),
      ),
    ),
  ),
)
```

`AnimationLimiter` ensures items scrolled into view later do NOT animate. Use it for the dashboard
tile grid (`staggeredGrid`) and first-load lists only, not for every list.

### 3.6 Press feedback + haptics (reusable)

```dart
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.haptic = true});
  final VoidCallback? onTap; final Widget child; final bool haptic;
  @override State<Pressable> createState() => _PressableState();
}
class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap == null ? null : () {
          if (widget.haptic) HapticFeedback.selectionClick();
          widget.onTap!();
        },
        child: AnimatedScale(scale: _down ? 0.97 : 1, duration: Motion.tap,
            curve: Curves.easeOut, child: widget.child),
      );
}
```

Haptic map: selection/toggle → `selectionClick`; log water/food → `lightImpact`; goal reached →
`mediumImpact`; destructive confirm → `heavyImpact`. Haptics are no-ops in tests and desktop, which is safe.
Prefer `InkWell` ripple for list rows (Material); use `Pressable` for cards and big tiles.

### 3.7 Route and tab transitions

- App-wide: `pageTransitionsTheme: PageTransitionsTheme(builders: { TargetPlatform.android: FadeForwardsPageTransitionsBuilder(), TargetPlatform.iOS: CupertinoPageTransitionsBuilder() })`.
- Bottom-nav tab switch: crossfade body only (`AnimatedSwitcher` with `FadeTransition`, `Motion.short`), never slide whole tabs.
- Detail drill-down from a metric tile: `Hero(tag: 'metric-steps', ...)` on the icon + value only (not the whole card),
  and wrap the Hero child in `Material(type: MaterialType.transparency)` to avoid text style flashes.
- Content resizing (expanding meal section, routine details): `AnimatedSize(duration: Motion.medium, curve: Motion.emphasized)`.
- Swapping values/icons: `AnimatedSwitcher` + `ValueKey(value)`.

### 3.8 Goal celebration (confetti)

```dart
// Owned by the dashboard State; dispose it.
late final _confetti = ConfettiController(duration: const Duration(milliseconds: 1200));

// Fire exactly once per goal per day. Persist `celebratedOn[goalId] = yyyy-MM-dd` in Hive.
ref.listen(stepProgressProvider, (prev, next) {
  final crossed = (prev?.ratio ?? 0) < 1 && next.ratio >= 1;
  if (crossed && !alreadyCelebratedToday('steps') && !MediaQuery.disableAnimationsOf(context)) {
    _confetti.play();
    HapticFeedback.mediumImpact();
  }
});

ConfettiWidget(
  confettiController: _confetti,
  blastDirectionality: BlastDirectionality.explosive,
  numberOfParticles: 24,
  maxBlastForce: 18,
  gravity: 0.25,
  colors: [context.colors.primary, context.fit.steps, context.fit.water, context.fit.fat],
)
```

With reduced motion, replace confetti with a static "Goal reached" badge + snackbar.

### 3.9 Charts

fl_chart animates data swaps through its `duration`/`curve` parameters: use `Motion.medium` and
`Motion.emphasized`. When switching the 1W/1M/3M range, keep the same number of spots where possible
so lines morph instead of jumping.

## 4. Reduced motion (required)

`MediaQuery.disableAnimationsOf(context)` true means: durations → `Duration.zero` for decorative motion,
no confetti, no wave loop (static fill level), no shimmer (static skeleton). Progress changes still update
instantly. Put a helper in `app_motion.dart`:

```dart
Duration motionDuration(BuildContext c, Duration d) =>
    MediaQuery.disableAnimationsOf(c) ? Duration.zero : d;
```

## 5. Performance (keep 60/120fps)

- Animate `transform`/`opacity` cheaply: prefer `FadeTransition`/`AnimatedOpacity` over `Opacity` rebuilt each frame;
  never animate `BackdropFilter` blur or `ClipPath` shape per frame on large areas.
- Pass static subtrees via the `child` parameter of `AnimatedBuilder`/`TweenAnimationBuilder`.
- `RepaintBoundary` around rings, wave, charts and confetti.
- `shouldRepaint` must compare fields (never return `true` blindly).
- Dispose every `AnimationController`, `ConfettiController`, and stream subscription.
- Profile with `flutter run --profile` + DevTools Performance; no frames over 16ms on the Today screen.

## 6. Testing animated widgets

- `pumpAndSettle()` **times out** on infinite animations (wave, shimmer, repeat()). In tests either:
  - wrap with `MediaQuery(data: const MediaQueryData(disableAnimations: true), child: ...)` so loops never start, or
  - use `await tester.pump(const Duration(seconds: 2));` instead of `pumpAndSettle`.
- For one-shot flutter_animate effects, pump past their total duration before asserting:
  `await tester.pump(Motion.long);`.
- Test the logic, not the pixels: e.g. confetti fires once when ratio crosses 1.0 (unit-test the
  "crossed and not yet celebrated today" function as pure Dart).
- Wrap test apps in the real `AppTheme` so `context.fit` is non-null.
