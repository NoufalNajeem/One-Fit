---
name: fit-one-fitness-ux
description: >-
  Product and UX patterns for Fit One's features: onboarding and goal setup, the Today
  dashboard hierarchy, fast food/water/weight logging, workout session player with rest
  timer, progress charts and streaks, reminders and idle alerts, units and locale, and
  the health formulas (Mifflin-St Jeor BMR, TDEE, macros, water goal) with safe limits.
  Use when designing a feature flow, deciding what a screen shows, or writing domain logic.
---

# Fit One Fitness UX Patterns

Principle: **logging must take under 5 seconds**, and the app must tell the user at a glance
"how am I doing today?" Visual rules live in `fit-one-design-system`; motion in `fit-one-motion-choreography`.

## 1. Onboarding (first launch only, ≤ 6 steps, skippable after step 3)

1. Welcome: one line of value ("Track steps, food and water in one place"), [Get started].
2. About you: name, sex (for BMR; offer "prefer not to say" → use average of both formulas), birth year, height, weight. Unit toggle at top (metric/imperial).
3. Goal: lose / maintain / gain + pace (0.25 / 0.5 kg per week). Show the resulting daily calorie target live as they choose.
4. Activity level: 5 options with plain descriptions ("Desk job, little exercise").
5. Permissions rationale cards (activity, notifications, Health Connect/Apple Health) shown **before** OS prompts, each with [Allow] and [Not now]. Denial is fine: the app works in manual mode.
6. Summary: daily targets (calories, macros, water, steps) with edit affordances → [Start]. Persist profile to Hive, set `onboardingComplete`.

Progress indicator at top (segmented), back allowed, values preserved between steps. Use sensible
defaults pre-filled (10,000 steps, 2,000 ml base) so "Next" always works.

## 2. Today dashboard hierarchy (top → bottom)

1. Header: greeting by time of day, date, streak count (lucide `flame`).
2. Hero rings: steps, calories eaten vs target, water. Tap a ring → detail.
3. Metric tiles (2×2): water (with quick +250 ml), calories remaining, active minutes, latest weight with trend arrow.
4. Contextual card (at most one): idle alert ("You've been still for 58 min, take a 2-min walk"), or next workout, or "Log lunch" if it's 13:00 and nothing logged.
5. Today's workout / recent activity.

Show "remaining" rather than "eaten" for calories (more actionable). Never show red for being slightly
over a goal; use `warning` amber, and red only for real errors.

## 3. Logging patterns

- **Global quick-add** (FAB → sheet): Food, Water, Weight, Workout. Two taps to a log.
- **Water:** preset chips 150 / 250 / 500 ml + custom; one tap logs and shows an undo snackbar (5s). Long-press a chip to edit presets.
- **Food:** search local food list + "Recent" and "Frequent" first; meal auto-selected by time of day; serving stepper; custom food form (name, kcal, P/C/F per serving). Swipe-to-delete with undo.
- **Weight:** numeric pad sheet with last value pre-filled, one entry per day (edit replaces), date selectable.
- **Undo over confirm** for adds and deletes of single entries. Confirm dialogs only for bulk/irreversible (reset all data).
- Every mutation persists to Hive immediately (offline-first) and updates providers. No "Save" buttons on simple logs.

## 4. Workout session player

- Routine = ordered exercises with sets × reps × weight (or duration).
- Session screen: current exercise large, set rows with checkboxes, previous-session values shown as hints ("Last: 3×10 @ 40 kg").
- Completing a set starts a **rest timer** (default 90s, adjustable ±15s) as a circular countdown with haptic at 10s and at 0, and a local notification if the app is backgrounded.
- Keep the screen awake during a session (only if a wakelock package is added; otherwise skip). Large tap targets (≥56dp) for sweaty hands.
- Finish → summary (duration, volume, sets, estimated kcal) + celebration if a personal record.
- Resume an interrupted session (persist session state to Hive on each set).

## 5. Progress & motivation

- Range segmented control 1W / 1M / 3M / 1Y. Charts: weight (line, with 7-day moving average as the bold line and raw points faint), steps (bars, goal dashed line), calories (bars vs target).
- Streak = consecutive days meeting the step OR logging goal; show a month heatmap. Streak freezes are not needed for v1.
- Insights in plain language from the data ("You walked 18% more this week than last"). Compute in pure Dart, unit-test them.
- Personal records list for workouts.

## 6. Notifications & idle alerts

- Defaults conservative: water reminders every 2h between 09:00–21:00 (only if behind schedule), idle alert after 60 min of no movement during waking hours, daily evening summary optional.
- Quiet hours respected; every reminder type has its own toggle in Profile.
- Copy: specific and kind. "500 ml to go. A glass now keeps you on track." Not "DRINK WATER!!!".
- Tapping a notification deep-links to the relevant log sheet.

## 7. Units, locale, time

- Store canonical metric values (kg, cm, ml, kcal); convert only at display. Unit preference in profile.
- Imperial: lb (1 kg = 2.20462 lb), ft/in, fl oz (1 fl oz = 29.5735 ml).
- Day boundary = local midnight; use `timezone` for scheduled notifications. Format with `intl` (`DateFormat.MMMEd()`, `NumberFormat.decimalPattern()`).

## 8. Health formulas (pure Dart in `lib/core/utils/`, fully unit-tested)

- **BMR (Mifflin-St Jeor):** male `10w + 6.25h − 5a + 5`, female `10w + 6.25h − 5a − 161` (w kg, h cm, a years).
- **TDEE = BMR × activity:** sedentary 1.2, light 1.375, moderate 1.55, very 1.725, athlete 1.9.
- **Calorie target:** lose 0.5 kg/wk ≈ −500 kcal, 0.25 kg/wk ≈ −250; gain mirrors with +. Floor at max(1200 female / 1500 male, BMR) and never suggest a deficit greater than 25% of TDEE.
- **Macros default:** protein 1.6 g/kg (cap 2.2 g/kg), fat 25% of kcal, carbs remainder. kcal per gram: P 4, C 4, F 9.
- **Water goal:** 35 ml × kg body weight, +500 ml per 30 min of logged exercise, clamp 1,500–4,000 ml, round to 50 ml.
- **Steps → distance:** stride ≈ height × 0.415 (male) / 0.413 (female). Steps → kcal ≈ steps × 0.04 × (weight/70).
- Validate inputs (height 100–250 cm, weight 30–300 kg, age 13–100) and test edge cases at the bounds.

## 9. Trust & safety

- Short disclaimer in onboarding summary and Profile: "Fit One gives general wellness guidance, not medical advice."
- No shaming language, no "bad food" labels. Users under 18 get maintain-only goals.
- Data stays on device; Profile offers export (JSON) and "Delete all data" with confirmation.
