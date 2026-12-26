---
name: fit-one-design-system
description: >-
  The full Fit One visual design system: ThemeData + ThemeExtension token setup,
  accessible color pairings (the orange fails contrast as small text on light),
  typography scale, spacing/radius/elevation, component specs (metric cards, rings,
  nav bar, buttons, inputs, sheets), per-screen layout blueprints, empty/error
  states, copy voice, and a visual QA checklist. Use before building or restyling
  ANY screen or widget, and before declaring UI work finished.
---

# Fit One Design System

Fit One should feel like a training partner: energetic, confident, readable at a glance
mid-workout. The memorable element is **the data itself**: big numerals, rings and the
water fill. Everything around it stays quiet. Do not decorate; let progress be the visual.

Companion skills: `fit-one-motion-choreography` (all animation), `fit-one-fitness-ux`
(flows and screen content), `flutter-accessibility-performance` (quality floor).

## 1. Token architecture (build this first)

All colors, spacing and radii live in `lib/core/theme/`. Widgets never contain hex literals
(AGENTS.md rule 3). Use a `ThemeExtension` for the brand/semantic tokens Material's
`ColorScheme` has no slot for.

```
lib/core/theme/
  app_colors.dart     // raw palette constants (the ONLY file with hex values)
  app_tokens.dart     // FitTokens ThemeExtension (semantic colors, gradients)
  app_spacing.dart    // Gap / Insets / Radii constants
  app_typography.dart // TextTheme builder
  app_theme.dart      // AppTheme.light() / AppTheme.dark()
```

```dart
@immutable
class FitTokens extends ThemeExtension<FitTokens> {
  const FitTokens({
    required this.steps, required this.water, required this.protein,
    required this.carbs, required this.fat, required this.calories,
    required this.ringTrack, required this.accentText, required this.heroGradient,
    required this.success, required this.warning,
  });

  final Color steps, water, protein, carbs, fat, calories;
  final Color ringTrack;   // unfilled part of progress rings
  final Color accentText;  // orange that passes AA as text on this surface
  final Gradient heroGradient;
  final Color success, warning;

  @override
  FitTokens copyWith({
    Color? steps, Color? water, Color? protein, Color? carbs, Color? fat,
    Color? calories, Color? ringTrack, Color? accentText, Gradient? heroGradient,
    Color? success, Color? warning,
  }) =>
      FitTokens(
        steps: steps ?? this.steps,
        water: water ?? this.water,
        protein: protein ?? this.protein,
        carbs: carbs ?? this.carbs,
        fat: fat ?? this.fat,
        calories: calories ?? this.calories,
        ringTrack: ringTrack ?? this.ringTrack,
        accentText: accentText ?? this.accentText,
        heroGradient: heroGradient ?? this.heroGradient,
        success: success ?? this.success,
        warning: warning ?? this.warning,
      );

  @override
  FitTokens lerp(FitTokens? other, double t) {
    if (other == null) return this;
    return FitTokens(
      steps: Color.lerp(steps, other.steps, t)!,
      water: Color.lerp(water, other.water, t)!,
      protein: Color.lerp(protein, other.protein, t)!,
      carbs: Color.lerp(carbs, other.carbs, t)!,
      fat: Color.lerp(fat, other.fat, t)!,
      calories: Color.lerp(calories, other.calories, t)!,
      ringTrack: Color.lerp(ringTrack, other.ringTrack, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      heroGradient: Gradient.lerp(heroGradient, other.heroGradient, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension FitThemeX on BuildContext {
  FitTokens get fit => Theme.of(this).extension<FitTokens>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}
```

Build `ColorScheme` explicitly (do not rely on `fromSeed` alone; it will drift the orange):
`ColorScheme.fromSeed(seedColor: AppColors.orange, brightness: b).copyWith(primary: ..., onPrimary: ..., surface: ..., ...)`.

## 2. Palette and accessible pairings

| Role | Dark theme | Light theme |
|---|---|---|
| background / `surface` | `#0D0F14` | `#F8F9FB` |
| card / `surfaceContainer` | `#161A22` | `#FFFFFF` |
| elevated / `surfaceContainerHigh` | `#1F2530` | `#EEF1F6` |
| `onSurface` (primary text) | `#F3F4F6` | `#111318` |
| `onSurfaceVariant` (secondary text) | `#9AA3B2` | `#5B6472` |
| `outlineVariant` (hairlines) | `#262C38` | `#E3E7EE` |
| `primary` (fills, rings, FAB) | `#FF6B2C` | `#FF6B2C` |
| `onPrimary` (text ON orange) | `#FFFFFF` | `#FFFFFF` |
| `accentText` (orange used AS text) | `#FF8F50` | `#C2410C` |
| steps | `#22C55E` | `#16A34A` |
| water | `#2EC4B6` | `#0E9F92` |
| carbs / fat | `#3B82F6` / `#F59E0B` | `#2563EB` / `#D97706` |
| error | `#F87171` | `#DC2626` |

**Contrast facts the agent must respect (WCAG AA = 4.5:1 for body text):**
- `#FF6B2C` on white is **2.8:1**, so it fails as text. On light theme, orange is for fills, rings,
  icons ≥24dp and large display numerals only. Small orange text on light uses `accentText #C2410C` (5.2:1).
- White on `#FF6B2C` is **2.8:1**. By the owner's choice (Round 46) text and icons on orange
  buttons are white (`onPrimary #FFFFFF`) in both themes, for the look, knowing it is below
  AA for small text. Keep button labels at labelLarge or bigger and weight 600+, and never put
  small or secondary text on orange. (The earlier near-black `#1A0B03` gave 7.4:1.)
- `#FF6B2C` on `#0D0F14` is 6.7:1, so orange text is fine in dark mode.
- Cyan/green semantic colors are fills on light theme; pair with a text label, never color alone.

Use orange sparingly: **one primary orange action per screen**. Semantic colors identify
a metric (steps are always green, water is always cyan) everywhere: ring, chart line, icon tint, chip.

## 3. Typography

Bundle fonts as assets (do not runtime-fetch; tests and offline users break).
Download TTFs into `assets/google_fonts/` and declare the folder in `pubspec.yaml`;
`google_fonts` will pick them up automatically. In tests also set
`GoogleFonts.config.allowRuntimeFetching = false;`.

- **Display / metrics:** `Barlow Semi Condensed` (600-700). Athletic scoreboard feel, compact numerals that fit in rings.
  Always apply `fontFeatures: [FontFeature.tabularFigures()]` to numbers that change, so digits don't jitter while counting up.
- **UI / body:** `Manrope` (400-700).

| Style | Font | Size/Line | Weight | Use |
|---|---|---|---|---|
| displayLarge | Barlow SC | 56/60 | 700 | Ring center value (steps) |
| displaySmall | Barlow SC | 36/40 | 700 | Metric card value |
| headlineMedium | Manrope | 24/32 | 700 | Screen title |
| titleMedium | Manrope | 16/24 | 600 | Card title |
| bodyLarge | Manrope | 16/24 | 400 | Body |
| bodyMedium | Manrope | 14/20 | 400 | Secondary text |
| labelLarge | Manrope | 14/20 | 600 | Buttons |
| labelSmall | Manrope | 12/16 | 500 | Units ("kcal", "ml"), axis labels |

Rules: sentence case everywhere (no ALL-CAPS labels). Units are smaller and in
`onSurfaceVariant`, baseline-aligned next to the value: **8,432** steps. Never more than
3 type sizes in one card.

## 4. Spacing, radius, elevation

- Spacing scale (4pt grid): `4, 8, 12, 16, 20, 24, 32, 40, 56`. Screen horizontal padding 20.
  Gap between cards 12, inside cards 16, section gap 28-32.
- Radius hierarchy: do NOT use one radius for everything.
  - Hero/dashboard summary card: 28
  - Standard cards: 20
  - Buttons, inputs, chips: full stadium (`StadiumBorder`) for primary CTAs, 14 for inputs
  - Bottom sheets: 28 top corners
- Elevation in dark mode = lighter surface tone, never drop shadows. In light mode use at most one
  soft shadow tier (`BoxShadow(blurRadius: 24, offset: Offset(0, 8), color: onSurface @ 6%)`) on
  cards, or a 1px `outlineVariant` border. Pick one approach and use it consistently.

## 5. Component specs

- **Hero ring card (dashboard top):** Concentric rings: steps (outer), calories, water (inner).
  Stroke 14dp outer, 12dp others, 6dp gap, `StrokeCap.round`, track = `ringTrack`.
  Center: displayLarge step count + labelSmall "of 10,000 steps". Tap opens the steps detail.
- **Metric tile (2-col grid):** icon (lucide, 20dp, semantic color, in 36dp tinted circle at 14% opacity),
  value displaySmall, unit labelSmall, thin linear progress (6dp, rounded) at bottom. Min height 132.
- **Bottom navigation:** M3 `NavigationBar`, 5 destinations (Today, Nutrition, Workouts, Progress, Profile), lucide icons,
  `indicatorColor` = primary @ 18%, selected icon = primary, labels always shown. Height 72.
- **Primary button:** `FilledButton`, stadium, height 56, orange fill, `onPrimary` text, labelLarge.
  Secondary = `FilledButton.tonal` on `surfaceContainerHigh`. Destructive = text button in error color + confirm dialog.
- **Quick-add FAB:** `FloatingActionButton.large` only on Today/Nutrition; opens a modal sheet (log food / water / weight / workout).
- **Inputs:** filled style, fill `surfaceContainerHigh`, no border at rest, 2dp primary border on focus,
  numeric fields use `keyboardType: TextInputType.numberWithOptions(decimal: true)` and show the unit as `suffixText`.
- **Steppers for water/servings:** large circular −/+ (56dp) around a big value. Better than a text field mid-day.
- **Charts (fl_chart):** no chart borders, no vertical grid, dashed horizontal grid in `outlineVariant`,
  axis labels labelSmall `onSurfaceVariant`, line width 3, curved, gradient area fill from semantic color @ 30% to 0%.
  Goal = dashed horizontal line with a small label. Touch tooltip uses `surfaceContainerHigh` background.
- **Bottom sheets:** `showModalBottomSheet(useSafeArea: true, isScrollControlled: true, showDragHandle: true)`.

## 6. Screen blueprints (mobile, ≤600dp)

```
TODAY                          NUTRITION                    WORKOUTS
┌──────────────────────┐       ┌──────────────────────┐     ┌──────────────────────┐
│ Good morning, Asha   │       │ 1,420 / 2,100 kcal   │     │ Continue: Push day   │
│ Thu, 19 Dec   🔥 6   │       │ ▓▓▓▓▓▓▓░░░ bar       │     │ [  Start workout  ]  │
│  ┌────────────────┐  │       │ P ◔  C ◑  F ◕ mini   │     ├──────────────────────┤
│  │  (( rings ))   │  │       ├──────────────────────┤     │ My routines (cards)  │
│  │    8,432       │  │       │ Breakfast    420 kcal│     │ Templates (h-scroll) │
│  └────────────────┘  │       │  · Oats 300          │     └──────────────────────┘
│ [Water ][Calories]   │       │ Lunch  + Add food    │
│ [Active][Weight  ]   │       │ ...                  │     PROGRESS: segmented 1W/1M/3M,
│ Idle alert banner    │       └──────────────────────┘     weight line chart, steps bar chart,
│ Today's workout card │                                    streak calendar heatmap.
└──────────────────────┘                                    PROFILE: avatar, goals, units, theme,
                                                            permissions, notifications, data export.
```

Left-align content; center only the ring hero. Greeting + date + streak occupy one compact header.
On >600dp switch to `NavigationRail` and a 2-column body (see `flutter-build-responsive-layout`).

## 7. Empty, loading, error, permission states

Every list/screen ships all four. No blank screens or bare spinners.
- **Empty:** lucide icon in a 64dp tinted circle + one sentence + one action. "No meals logged yet today." [Log breakfast]
- **Loading:** skeleton shapes matching the final layout (shimmer via `flutter_animate` `.shimmer()`), max 1.5s before content.
- **Error:** say what failed and the fix. "Couldn't read steps from Health Connect. [Open settings]". Never apologize, never "Oops".
- **Sensor unavailable (emulator/desktop):** show a friendly manual-entry mode, never a crash or a zero that looks like real data.

## 8. Copy voice

Plain verbs, sentence case, encouraging but not cheesy, second person. Same name for an action
across the flow: button "Log water" → snackbar "Water logged". Numbers formatted with `intl`
(`NumberFormat.decimalPattern()`), e.g. 8,432 not 8432. Avoid "Submit", "Oops", exclamation-mark spam,
emoji in core UI (streak flame icon is lucide `flame`, not an emoji).

## 9. Anti-patterns (reject these)

- Identical cards with the same radius and shadow for everything; gradients as decoration on every card.
- Orange on more than one CTA per screen, or orange body text on light backgrounds.
- Raw `Colors.xxx` / hex in widgets; `Icons.xxx` instead of `LucideIcons.xxx`.
- Numbers without units, or values that animate with jittering proportional digits.
- Fade-and-slide on every element of every screen (see motion skill for the one-hero rule).
- Placeholder copy ("Lorem", "Item 1", "Title") left in shipped screens.

## 10. Visual QA checklist (run before finishing any UI task)

- [ ] Both light and dark themes checked; no hardcoded colors (`grep -rn "Color(0x" lib/ --include=*.dart` hits only `app_colors.dart`).
- [ ] Text scale 1.3× and 2.0× (`MediaQuery` `textScaler`): no overflow stripes, rings' center text uses `FittedBox`.
- [ ] Small width 320dp and large 840dp render correctly.
- [ ] Every screen has empty/loading/error states.
- [ ] One orange primary action per screen; semantic colors consistent with the table above.
- [ ] Tap targets ≥48dp; icon-only buttons have `tooltip`/semantics label.
- [ ] Numbers use tabular figures + locale formatting + units.
- [ ] `flutter analyze` and `flutter test` pass.
