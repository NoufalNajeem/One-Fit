# Fit One code review (2026-12-19)

Baseline at review time: `flutter analyze` clean, `flutter test` 7/7 passing.
Fix every item below, tick it off here, then re-run `flutter analyze` and `flutter test`.
Follow `.agents/skills/` (design system, motion, fitness UX, accessibility) while fixing.

## P0 – Wrong data shown to the user

- [x] **1. Remove seeded fake metrics.** `lib/core/storage/fit_storage.dart` `_seedDefaultsIfEmpty()` writes 7 days of invented steps/water/calories/weight (weight 75.2 → 74.0 kg regardless of the user). Progress charts show it as real history. `resetAllData()` re-seeds it. Seed nothing into the metrics box; show empty states instead. Keep the two example routines only as clearly labelled templates.
- [x] **2. Remove the 6,240 step default** in `ActivityNotifier.build()` (`lib/core/providers/fit_providers.dart`). Start at 0 / last persisted value for today.
- [x] **3. Remove history fallbacks** in `todayWaterMlProvider` and `dailyNutritionTotalsProvider`. They read the seeded snapshot and invent a 30/45/25 macro split when nothing is logged. Today's totals come from today's logs only.
- [x] **4. Day rollover.** `WaterLogNotifier`, `FoodLogNotifier` and `ActivityNotifier` load "today" once in `build()`. If the app stays open past midnight, yesterday's entries count toward the new day and steps keep accumulating. Add a current-date provider that updates at local midnight and on app resume (`AppLifecycleListener`); log/step providers watch it. Steps reset per day (re-baseline the pedometer).
- [x] **5. Celebrate once per goal per day, persisted.** `_celebratedSteps` / `_celebratedWater` in `dashboard_screen.dart` are in-memory, so confetti replays on every launch after a goal is met. The check also runs in a post-frame callback on every build. Persist `celebrated[goalId] = yyyy-MM-dd` in Hive, detect the crossing with `ref.listen` (prev < goal ≤ next), skip confetti when reduced motion is on.
- [x] **6. Water reminders actually repeat.** `NotificationService.scheduleWaterReminder` schedules a single one-shot notification, rescheduled only when water is logged. Schedule at the interval only between 09:00–21:00 (configurable quiet hours), only while behind goal, and cancel when the goal is reached.

## P1 – Platform / release blockers

- [x] **7. iOS HealthKit capability.** No `Runner.entitlements` / HealthKit capability in the Xcode project, so `requestAuthorization` fails on iOS. Add `com.apple.developer.healthkit` entitlement and enable it in `project.pbxproj`.
- [x] **8. Request least privilege.** `requestHealthAuthorization()` asks READ_WRITE for STEPS and WEIGHT, but the app never writes. Request READ only for STEPS, ACTIVE_ENERGY_BURNED, WEIGHT; remove `WRITE_STEPS` / `WRITE_WEIGHT` from `AndroidManifest.xml` and drop `NSHealthUpdateUsageDescription` unless writing is added. Remove `SCHEDULE_EXACT_ALARM` (unused; inexact mode is used, and Play restricts it).
- [x] **9. Sensor lifecycle & battery.** Accelerometer/pedometer subscriptions never pause, and every pedometer event writes to Hive. Pause on `AppLifecycleState.paused`, resume on `resumed`; persist steps at most every 5 minutes and on pause.
- [x] **10. Startup.** `main()` awaits `NotificationService.init()` before `runApp`; move it after the first frame. Fonts are fetched at runtime via `GoogleFonts.plusJakartaSansTextTheme`, so bundle the TTFs in `assets/google_fonts/` and set `GoogleFonts.config.allowRuntimeFetching = false`. Then remove the `useGoogleFonts` flag hack.

## P2 – Design-system and accessibility violations

- [x] **11. Contrast.** `onPrimary: Colors.white` in both themes (`app_theme.dart`) is ~2.8:1 on `#FF6B2C`, which fails WCAG AA. Use near-black `#1A0B03` per `fit-one-design-system`. Same for the `Colors.white` text on orange in `workouts_screen.dart`. Orange used as small text on the light theme must use the `accentText` token (`#C2410C`).
- [x] **12. Typography.** 64 `fontSize:` literals in features/widgets; use `textTheme` styles. All changing numbers use `FontFeature.tabularFigures()` and `NumberFormat.decimalPattern()` (8,432 not 8432).
- [x] **13. Reduced motion.** Zero uses of `MediaQuery.disableAnimationsOf`. The water wave and `ExerciseDemoVisualizer` loop forever; confetti always plays. Stop loops / zero durations / static badge instead of confetti when reduced motion is on.
- [x] **14. Performance.** No `RepaintBoundary` anywhere; add around progress rings, water bottle, exercise visualizer, charts, confetti.
- [x] **15. Semantics.** Zero `Semantics` widgets. Rings, water bottle and charts need labels/values (e.g. "Steps, 8,432 of 10,000, 84 percent"); see `flutter-accessibility-performance`. Add an a11y guideline widget test per screen.
- [x] **16. Copy.** 22 strings joined with " · " and title-case notification copy ("Time to Stand & Move!", "Fit One Daily Pulse"). Use sentence case, plain wording, per the design system copy rules.

## P2 – Leftover demo / placeholder UI

- [x] **17.** "Test alert" idle demo button (`triggerIdleReminderDemo`) and the manual daily-summary notification card on the dashboard: show only under `kDebugMode`.
- [x] **18.** "+500 steps" button: show manual step entry only when the pedometer is unavailable/denied.
- [x] **19.** `_NextWorkoutCard` falls back to a fake "Upper Body Push Power · Today · 6:00 PM" when there are no routines; show an empty state instead. `CustomRoutine.scheduledTimeLabel` stores "Today · 6:00 PM" as text, which is stale tomorrow. Store a `DateTime`/weekday schedule and format at display.

## P2 – Health logic

- [x] **20. Calorie safety.** `NutritionCalculator.buildPlan` floors deficits at 1200 for everyone and allows a 28% "aggressive" cut. Floor = max(BMR, 1500 male / 1200 female / 1350 other), cap deficit at 25% of TDEE; update the enum label. Unit-test the bounds.
- [x] **21. Age.** `UserProfile.age` is a stored int that never increases. Store `birthYear` and derive age (migrate existing maps).
- [x] **22. Food data.** Only 24 hand-written foods; some numbers are off (e.g. "Wild Atlantic Salmon" uses farmed-salmon values: wild ≈ 182 kcal / 100 g) and `healthBenefits` contain unsupported claims ("hormone balance"). Replace with a bundled JSON asset built from USDA FoodData Central (public domain, ~200 common foods), neutral factual notes, and add a custom-food form.

## P3 – Tests to add

- [x] Day rollover (logs from yesterday don't count today; steps reset).
- [x] Celebration fires once per goal per day and survives restart.
- [x] Water reminder window and cancel-on-goal logic (pure function).
- [x] Calorie floor/cap edge cases; macro grams sum back to target kcal (±1%).
- [x] Empty states render with no data (no fake numbers).

---

# Round 2 review (2026-12-19, after phases 1-9)

Verified: all round 1 items fixed. `flutter analyze` clean, `flutter test` 19/19 passing (3 consecutive runs).

## P0

- [x] **23. Step tracking stops at midnight.** `ActivityNotifier.build()` watches `currentDateKeyProvider`, so at midnight the provider rebuilds and `ref.onDispose(_cleanupAll)` cancels the pedometer/accelerometer streams and disposes `_lifecycle`. Nothing restarts them (`startMonitoring()` is only called from `TodayScreen.initState`). `_lifecycle ??=` can also keep a disposed listener. Result: no live steps or idle detection after midnight until the app is reopened. Fix: keep sensor subscriptions and the lifecycle listener out of the date-dependent rebuild (e.g. a separate long-lived sensor provider that the day-scoped state listens to), or restart monitoring at the end of `build()` and null fields in cleanup. Persist yesterday's in-memory snapshot before the rollover (up to 5 min of steps is currently lost). Add a test that simulates rollover and asserts streams are still subscribed.
- [x] **24. Water reminders stop for days the user doesn't log.** `syncWaterReminders` schedules slots only until today's waking end, and it's only called on onboarding, profile save and water logging. A user who opens the app tomorrow without logging (the user who most needs reminders) gets none. Re-sync on app start, on resume and on day rollover. Move the sync into `WaterLogNotifier` (add/remove/undo) instead of four UI call sites (`today_screen.dart`, `water_sheet.dart`, `profile_screen.dart`, `onboarding_screen.dart`), which also fixes the missing re-sync after deleting an entry.

## P1

- [x] **25. Notification calls race init.** `NotificationService.init()` runs un-awaited in a post-frame callback, and every method returns early `if (!_initialized)`. Early calls (reminder sync on launch, rest timer) are silently dropped. Make methods `await init()` lazily (memoise the init Future) instead of returning.
- [x] **26. Idle alert is foreground-only, so it rarely helps.** Streams pause on background (correct for battery), so the alert only fires while the app is open on screen. Pick one honest behaviour: (a) on pause, schedule a "time to move" notification at now + threshold within waking hours, and on resume cancel it if steps increased (Health/pedometer delta); or (b) relabel as "move break reminders" scheduled every N minutes in waking hours. Document the choice in the sensors skill.
- [x] **27. Streak shows 0 until today's goal is met.** `_computeStreakDays` in `today_screen.dart` starts counting from today, so a 30-day streak displays 0 every morning. Start from yesterday and add today only if met. Also the 60%-of-goal threshold isn't explained anywhere in the UI; use the real goal or say "60% of goal" in the label. Move it to a pure function in `lib/core/utils/` with tests.
- [x] **28. Daily summary notification is never sent.** `showDailySummaryAlert` has no callers. Either schedule it (evening, opt-in toggle in Profile) or delete it.

## P2

- [x] **29. Health sync is manual only.** Steps from Health are only fetched when the user taps "Sync with Health". Auto-sync on app start/resume when permission was granted (take max with pedometer as now).
- [x] **30. "Active minutes" is invented.** `activeMinutes = steps / 100` is shown as a measured value. Label it "est." or read active minutes / exercise time from Health when available.

---

# Round 3: feature requests (2026-12-19)

Do these after the Round 2 fixes. Follow `fit-one-fitness-ux` and `fit-one-design-system`. All formulas go in `lib/core/utils/` as pure functions with unit tests.

## F1. Kerala food focus

- [x] Add a **"Kerala"** category to `assets/data/foods.json` (keep the same schema) with at least 60 everyday Kerala foods, using household servings people actually eat (1 piece, 1 cup, 1 ladle, 1 plate):
  - Breakfast: puttu (rice / wheat / ragi), kadala curry, appam, idiyappam, palappam, dosa, idli, uzhunnu vada, sambar, coconut chutney, upma, pathiri.
  - Rice and meals: Kerala matta (red) rice, white rice, kanji with payar, sadya plate, parippu curry, avial, thoran (cabbage / beans), olan, kaalan, pulissery, erissery, moru curry, rasam, sambar, pachadi, kichadi.
  - Non-veg: meen curry (fish curry), meen varuthathu (fish fry), karimeen pollichathu, chemmeen (prawn) curry, mathi (sardine) fry, chicken curry, Kerala chicken fry, beef ularthiyathu, beef curry, mutton stew, egg roast, egg curry, duck roast.
  - Other: kappa (tapioca) boiled, kappa puzhukku, Malabar parotta, chapati, biryani (Thalassery / Malabar), ghee rice, vegetable stew.
  - Snacks and sweets: pazham pori, banana chips, unniyappam, achappam, kozhukatta, ela ada, parippu vada, uzhunnu vada, sukhiyan, pal payasam, ada pradhaman, sharkara upperi.
  - Drinks: moru (spiced buttermilk), sulaimani, chaya with milk and sugar, tender coconut water, Nendran banana (fruit).
- [x] **Data source:** compute each dish from its ingredients using IFCT 2017 (Indian Food Composition Tables, NIN Hyderabad) and USDA FDC for any missing ingredients, using a standard home recipe. Put the source and assumptions in `note` (e.g. "Approx. 1 ladle (150 g), home recipe with 1 tsp coconut oil"). Mark these entries `approximate: true` and show an "approx." badge in the UI. Never invent numbers without a recipe basis.
- [x] **Coconut oil and coconut are the hidden calories.** For curries and fries, offer an oil level on log (light ½ tsp / normal 1 tsp / rich 2 tsp, about 40 kcal per tsp) that adjusts calories and fat.
- [x] **Quick combos** for one-tap logging: "Puttu + kadala curry", "Appam + egg/veg stew", "Rice + fish curry + thoran", "Kappa + meen curry", "Parotta + beef fry", "Sadya". Each combo logs its component items.
- [x] Show Kerala foods first in search and "Popular" when the profile cuisine preference is Kerala. Add the preference to onboarding as one optional question ("Food you usually eat": Kerala / South Indian / North Indian / Other), default Kerala.

## F2. Protein goal based on the user

- [x] Replace the flat 1.6 g/kg. Target protein in g/kg of **reference weight**:
  | Situation | g/kg |
  |---|---|
  | Sedentary, maintain (ICMR-NIN RDA for Indian adults) | 0.8–1.0 |
  | Active / training, maintain | 1.2–1.6 |
  | Fat loss (deficit) | 1.6–2.2 (default 1.8) |
  | Muscle gain (surplus) | 1.6–2.0 (default 1.8) |
  | Age 60+ | at least 1.0–1.2 |
- [x] **Reference weight:** use actual weight when BMI < 25. Otherwise use the weight at BMI 25 for the user's height (prevents absurd targets like 190 g for a 120 kg sedentary person). Clamp the final value to the 45%-of-kcal cap as now.
- [x] Show it as **a target plus a range**: "Protein goal: 110 g a day (range 95–130 g)", with a one-line "Why this number" sheet showing weight × factor and the reason. Recalculate when weight, goal or activity changes.
- [x] Show protein progress on Today and Nutrition with "X g to go", and suggest 2–3 Kerala foods that would close the gap (e.g. "2 eggs + 1 cup kadala = 25 g").
- [x] Tests: each row of the table, the BMI ≥ 25 reference-weight branch, age 60+, and the kcal cap.

## F3. First-class (complete) protein guide

- [x] Add `isCompleteProtein` and `proteinQuality` (complete / complementary / incomplete) to food items.
  - Complete (first-class): eggs, milk, curd, moru, paneer, fish (mathi, ayala, karimeen, chemmeen), chicken, beef, mutton, soya chunks, tofu.
  - Complementary pairs (complete when eaten together): rice + parippu, puttu + kadala, idli/dosa (rice + urad), rice + payar, chapati + dal.
- [x] Badge complete proteins in food lists. On the Nutrition screen add a card: "Complete protein today: 3 of 4 meals". Give a gentle tip when a meal has none.
- [x] A short "Protein guide" article in a Learn section: what first-class protein means, the best Kerala sources with protein per serving, and vegetarian combinations. Plain language, no medical claims.

## F4. Weight loss and weight gain tips

- [x] Add `assets/data/tips.json` with about 40 short, practical tips tagged by goal (`lose` / `gain` / `maintain` / `all`) and context (`food` / `activity` / `sleep` / `kerala`). Kerala-specific examples:
  - Lose: fill half the plate with thoran/avial before rice; switch parotta to chapati or puttu; measure coconut oil with a spoon instead of pouring; choose meen curry over fish fry; have moru instead of sweet chaya; keep payasam and banana chips to sadya days.
  - Gain: add an egg roast or kadala to breakfast; have a banana + milk snack; add ghee or extra coconut to rice; eat 4–5 times a day; train with progressive overload so the gain is muscle.
  - All: protein in every meal; 7–8 h sleep; water before meals; weigh at the same time each morning.
- [x] Show **one tip a day** on Today matching the user's goal, dismissable, with an "All tips" list in Learn. Tone is encouraging; no shaming, no "bad food" labels. Users under 18 get only `maintain` / `all` tips.

## F5. Warm-up and stretching around workouts

Evidence-based order: **dynamic warm-up before**, **static stretching after**. Long held static stretches right before lifting can reduce strength, so don't put them before a workout.

- [x] Add a `warmup` and a `cooldown` category to `assets/data/exercises.json`. Source movements and images from free-exercise-db's "stretching" category where possible, otherwise use text-only steps:
  - Warm-up (5–7 min, dynamic): 2–3 min light cardio (marching / jumping jacks / skipping), arm circles, shoulder rolls, hip circles, leg swings, bodyweight squats, walking lunges, cat-cow, inchworm, plus 1–2 light warm-up sets of the first exercise (about 50% weight).
  - Cool-down (5 min, static, 20–30 s holds): chest stretch, triceps/overhead stretch, quad stretch, hamstring stretch, hip flexor stretch, glute (figure-4) stretch, calf stretch, child's pose.
- [x] **Session player flow:** Warm-up → Workout → Cool-down. The warm-up and cool-down are picked to match the routine's muscle groups (e.g. a leg day gets leg swings, hip circles and squats). Each step shows a timer and a "Skip warm-up" option. Show a reminder if the user skips the warm-up 3 sessions in a row.
- [x] Short "Why warm up?" and "Why stretch after?" explainers (1–2 sentences each) in the player and in Learn.

## F6. Learn section

- [x] Add a Learn entry (in Profile, or as a card on Today) holding the protein guide, the tips list, the warm-up/stretching explainers and a Kerala eating guide. Content is local (bundled JSON/markdown), works offline, and every article ends with the wellness disclaimer.

## Tests for Round 3
- [x] Protein target table and BMI reference-weight logic.
- [x] Oil-level adjustment changes kcal/fat correctly.
- [x] Combo logging creates all component entries.
- [x] Daily tip selection respects goal and age.
- [x] Warm-up/cool-down selection matches routine muscle groups.

---

# Round 4: workout sessions, weekly split, Manglish food search (2026-12-19)

Product decisions from the owner:
- **The interface stays in English.** Do not add a Malayalam UI toggle; ignore that suggestion in `reports/Kerala fitness app market.md`.
- Food search must accept **Manglish** (Malayalam typed in English letters) and common spelling variants.

## What already exists (keep and build on it)
- `WorkoutRoutine` with `weekdays`, preferred time and exercise list; routine builder with Mon–Sun chips (`workouts_screen.dart`).
- "Start workout" on each routine card → `SessionPlayerScreen` with warm-up → workout → cool-down, elapsed timer, rest timer (exercise default, ±15 s, skip), per-set check-off, per-set weight ±2.5 kg, finish summary (duration, sets, volume), session saved in Hive and resumable.
- A "Last: 3x10 @ 40 kg" hint showing only the first set of the most recent session.

## W1. Weekly split planner ("my week")
- [x] Add a **Weekly plan** view at the top of the Workouts tab: 7 rows Mon–Sun. Each day is a workout day with a user-written label (e.g. "Chest + Pull", "Push", "Legs + Abs") and an ordered exercise list, or a **Rest day**.
- [x] Editing a day: rename the label, add exercises from the library (search plus muscle filter), reorder by drag, remove, and set per exercise: target sets, target reps (single number or range like 8–12) and rest seconds. "Copy from another day" and "Duplicate day" shortcuts.
- [x] Data: reuse `WorkoutRoutine` as the day plan (one routine per weekday, `weekdays: [n]`) with new fields `dayLabel` and per-exercise targets (`List<PlannedExercise>{exerciseId, targetSets, targetRepsMin, targetRepsMax, restSeconds}`). Migrate existing routines (old `exerciseIds` → defaults). Starter templates offer full splits: Push/Pull/Legs, Upper/Lower, Bro split (Chest, Back, Shoulders, Arms, Legs), Full body 3×/week.
- [x] Today's day is highlighted, with a "Today: Chest + Pull, 6 exercises" card on the Today screen.

## W2. "Start session" flow
- [x] A primary **Start session** button on the Workouts tab (and the Today workout card). It opens a setup sheet:
  1. **Which workout?** Defaults to today's planned day; lets the user pick any other day ("Monday: Chest + Pull"), a saved routine, or "Empty session" (add exercises as you go).
  2. **Preview:** exercises with **what you did last time** for that day.
  3. **Rest time:** default rest between sets for this session (60 / 90 / 120 / 180 s, or custom), used unless an exercise overrides it.
  4. **Warm-up:** on/off (default on).
  5. [Start].
- [x] Mid-session: add an exercise, swap an exercise, reorder, add a set, delete a set. Changes can optionally be saved back to the day plan when finishing ("Update Monday's plan with these changes?").

## W3. Logging every set: reps + weight
- [x] Each set row shows: set number, **previous** (that set's reps × weight from the last session of the same day plan, greyed), a **weight** field and a **reps** field (number keyboard, typed directly, plus ± steppers; weight step 2.5 kg / 5 lb, configurable), and a done checkbox. Optional set type: warm-up / working / drop set / to failure.
- [x] **Prefill** weight and reps from the previous session's same set, not the hard-coded 20 kg. First time: empty weight, target reps.
- [x] Marking a set done records `completedAt` and starts the rest timer. Store per set: `reps`, `weightKg`, `completedAt`, `setType`, and optionally `rpe` (1–10).
- [x] Bodyweight exercises log reps (and added weight if any); timed exercises (plank) log seconds.
- [x] Rest timer: shows the countdown with haptic + notification when done (already present); also show **actual rest taken** between sets.

## W4. Session summary and history
- [x] Finish summary: total duration, active vs rest time, exercises, sets, **total reps**, total volume (kg), and per exercise a table of every set (reps × weight), plus PR badges ("New best: Bench press 60 kg × 8").
- [x] **History** list in the Workouts tab: every finished session (date, day label, duration, volume), tap to see full set-by-set detail; edit or delete a past session.
- [x] **Exercise detail → Progress:** chart of best set weight, estimated 1RM (Epley: weight × (1 + reps/30)) and volume per session over time; list of past sessions for that exercise; personal records (heaviest weight, most reps at a weight, best e1RM, best volume).
- [x] **Progressive overload hint** when starting a set: if all target reps were hit at the same weight last time, suggest "+2.5 kg today", otherwise "Aim for 1 more rep than last time". Pure function in `lib/core/utils/` with tests.
- [x] Progress tab: weekly workout count and weekly volume chart.

## M1. Manglish food search (UI stays English)
- [x] Add an `aliases: List<String>` field to food items. For every Kerala food (and common Indian foods), add Malayalam names written in English letters and spelling variants, for example:
  - puttu → putt, puttu podi; kadala curry → kadla curry, kadala kari, black chana curry
  - appam → aapam, palappam, vellayappam; idiyappam → idiappam, noolputtu, nool puttu, string hoppers
  - pazham pori → pazhampori, ethakka appam, banana fritter, ethapazham pori
  - meen curry → meen kari, fish curry, meen mulakittathu; meen varuthathu → meen fry, fish fry
  - kappa → kapa, tapioca, maracheeni, cassava; kappa puzhukku → kappa vevichathu
  - parotta → porotta, barotta, paratta, malabar parotta
  - beef ularthiyathu → beef olathiyathu, beef fry, beef roast; kozhi curry → chicken curry, kozhi kari
  - mutta → egg, mutta roast, egg roast; mathi → chaala, sardine; ayala → mackerel; chemmeen → konju, prawns
  - chaya → chai, tea; kattan chaya → black tea; moru → sambharam, buttermilk; choru → rice, matta choru, red rice; ney choru → ghee rice; kanji → rice gruel
  - parippu → dal, parippu curry; cherupayar → green gram, moong, payar; avial → aviyal; thoran → thoren, mezhukkupuratti; chammanthi → chutney; payasam → paysam, pradhaman; sambar → sambhar
- [x] Search matches name **and** aliases after **Manglish normalisation** applied to both query and terms: lowercase; strip spaces and punctuation; collapse doubled letters (`pazhamppori` = `pazhampori`); map `ee→i`, `oo→u`, `aa→a`, `th→t`, `dh→d`, `ph→f`, `w→v`; treat `zh`, `l` and `z` as equivalent (`pazham` = `palam` = `pazam`). Rank results: exact name/alias > prefix > contains > fuzzy (Levenshtein distance ≤ 1 for 4–6 character queries, ≤ 2 for 7+).
- [x] Results always display the English name with the matched alias in small text ("Kerala porotta, matched 'barotta'") so users learn the canonical name.
- [x] Custom foods can have aliases too. No-result state offers "Create custom food '<query>'".
- [x] Put the normaliser and ranking in `lib/core/utils/food_search.dart` (pure) with tests for each example above.

## Tests for Round 4
- [x] Previous-set lookup returns the same set index from the last session of the same day plan.
- [x] Prefill uses previous values; first-time sessions don't invent weights.
- [x] Summary totals: duration, total reps, volume, per-exercise set table.
- [x] PR detection and e1RM calculation.
- [x] Progressive overload suggestion rules.
- [x] Day-plan migration from old routines.
- [x] Manglish search: every alias example above finds its food; typos within distance find the food; ranking order.

---

# Round 5 review (2026-12-19, after Round 4)

Verified in code: Rounds 2, 3 and 4 implemented (weekly split planner with day labels and rest days, start-session sheet, per-set reps/weight/type/RPE logging with previous values and actual rest, history, e1RM/PRs, overload hints, 339 Manglish aliases covering all 73 Kerala foods, midnight-safe sensors, launch/resume reminder sync, lazy notification init, streak from yesterday).

- [x] **31. Build was broken (fixed by reviewer).** `lib/features/progress/progress_screen.dart` contained three identical copies of `_WeeklyWorkoutsSection` (an edit was applied three times), so `flutter analyze` reported duplicate_definition errors and the app could not compile even though REVIEW.md was fully ticked. The two duplicate copies were removed; behaviour unchanged. **Always run `flutter analyze` as the very last step before saying a task is done.**
- [x] **32. (resolved: the unfinished file is no longer in `test/`; analyze and tests are clean)**
  Original:  `test/capture_flow_previews_test.dart` doesn't compile** (7 errors: `read`/`dispose` on a nullable receiver, lines ~309–595). It was being written at review time; finish it or keep it out of `test/` so `flutter test` stays green.
- [x] **33. (fixed by reviewer: summary copy no longer embeds stale numbers)**
  Original:  Daily summary shows morning numbers in the evening.** `notificationCoordinatorProvider` computes "steps remaining / water remaining" when it schedules, often hours before the evening notification fires. Use generic copy ("Check today's progress") or reschedule whenever steps/water change (debounced).
- [x] **34. (fixed by reviewer: `WorkoutAnalytics.nextWorkoutSummaryLabel`, tested in `test/summary_label_test.dart`)**
  Original:  Summary's "next workout" ignores the weekly plan.** It uses `routines.first.name`; use today's (or tomorrow's) planned day label, and say "Rest day" when it is one.

- [x] **35. Workouts tab labels wrapped letter by letter** ("Hom e", "Wee k", "Hist ory") on a 390 dp phone because each segment had an icon plus a label. Fixed by reviewer: icons removed, labels only.

## Reviewer notes from the 30 screen previews
Checked all 30 flow screenshots. Findings still open (low priority, owner to decide):
- Previews are rendered in a headless test where the Material icon font is missing, so some toggles show an empty square instead of a check mark (Metric/Imperial, Best weight). Verify on a real device; not treated as an app bug.
- Learn tab bar: when scrolled, the tab labels overlap ("Warm-up & stretch rotein guide"). Check the scrollable tab bar on a real device.
- Onboarding step 1 has a large empty area below the button; consider centring the content vertically or adding the app's value points.

---

# Round 6: Recomp tab (built by reviewer, 2026-12-19)

Owner request: a tab for people who want to lose fat while building or preserving muscle ("skinny-fat to muscular"), for gym users.

- [x] **R1. New 6th tab "Recomp"** (`lib/features/recomp/recomp_screen.dart`, between Workouts and Progress). Starting-point assessment using South Asian cut-offs (BMI 23/25, waist 90/80 cm, waist-to-height 0.5, body fat), three goals (Lose fat keep muscle / Skinny-fat to muscular / Build muscle stay lean), daily targets, training plan with "Add to my weekly plan", weekly check-in, waist trend chart, Kerala eating tips, medical disclaimer.
- [x] **R2. Pure logic** in `lib/core/utils/recomp_calculator.dart`: `assess`, US Navy body-fat estimate, `applyGoalToProfile`, `proteinFactors`, `trainingAdvice`, `strengthTrendPct` (e1RM trend from workout sessions, ignores warm-ups), `weightSlopeKgPerWeek`, `waistChangeCm`, `evaluateCheckIn` (on track / too fast / stalled / wrong direction / recomp working, with a kcal adjustment).
- [x] **R3. One source of truth for targets.** Choosing a goal sets `UserProfile.bodyGoal` + `goalType`/`goalPace`, so calories, protein and macros on Today, Nutrition and Recomp all agree. Protein follows the goal (cut 1.8-2.4, recomp 1.8-2.2, lean bulk 1.6-2.2 g/kg of reference weight, within the 45%-of-kcal cap). Skinny-fat recomp eats at maintenance. Deficit still capped at 25% and floored at BMR/sex floors; under-18s stay on maintenance.
- [x] **R4. Data:** `BodyMeasurement` (waist, neck, hip, chest, arm, thigh, body fat) in a new Hive box, included in JSON export and "Delete all data". Measurement sheet with validation.
- [x] **R5. Tests:** `test/recomp_calculator_test.dart` (30 cases) and `test/recomp_screen_test.dart` (6 widget tests incl. shell navigation at 360 dp). Full suite and `flutter analyze` clean.

Open follow-ups (not built):
- [x] **R6. Weekly reminder (done by reviewer: Sunday 9:00 repeating notification, opt-in switch in the Recomp tab and Profile, `RecompCalculator.nextWeeklyOccurrence`, resynced by the notification coordinator)**
  Original: Weekly reminder notification "Log your waist and weight" (Sunday morning), opt-in in Profile.
- [x] **R7. Progress photos (done by reviewer: front/side/back, camera or gallery via `image_picker`, copied into the app's private documents folder, grid, full-screen viewer with delete, before/after compare showing the weight and waist nearest each photo; iOS camera and photo-library usage strings added; photos are removed by Delete all data; never uploaded)**
  Original: Progress photos (front/side/back, side-by-side compare). Needs an image picker dependency and private on-device storage; keep offline-only.
- [ ] **R8. Imperial users:** measurements are cm only; add inches input/display when `unitSystem` is imperial.
- [ ] **R9. Onboarding goal step:** offer "Body recomposition" there too, and show a Recomp card on Today when a goal is set (check-in verdict + "Log waist" shortcut).
- [ ] **R10. Estimate accuracy:** tape-based body fat is +/-3-4 points. Consider an optional manual entry from a DEXA/InBody report (field already exists on the model, no UI yet).

## Round 6 follow-up fixes (reviewer)
- [x] "Delete all data" did not clear body measurements in memory (provider not invalidated). Fixed, and it now also deletes photo files. Test: `test/progress_photos_test.dart`.
- Still open: R8 (inches for imperial users), R9 (onboarding step and a Today card for Recomp), R10 (manual body-fat entry).
- Verify on a real device: camera and gallery permission prompts on Android and iOS, and that the Sunday 9:00 notification arrives.

---

# Round 7: online food lookup (built by reviewer, 2026-12-19)

- [x] **O1. Barcode scan** (`features/nutrition/barcode_scanner_screen.dart`, `mobile_scanner`): scan EAN/UPC codes or type the number (typing also works when camera permission is denied). Lookup in Open Food Facts; found foods are saved to the phone as custom foods so they work offline afterwards; unknown codes offer "Create custom food".
- [x] **O2. Online text search fallback:** "Search online" when no local match, plus "Not here? Search online" at the end of results. Open Food Facts always; USDA FoodData Central only if built with `--dart-define=USDA_API_KEY=<free key from api.data.gov>`.
- [x] **O3. Honest states:** found / not found / offline / error are separate (`OnlineStatus`), with retry. Results are labelled "unverified" and saved foods carry an "approx." note. Local Kerala foods are always searched first; nothing is sent unless the user taps scan or online search.
- [x] **O4. Tests:** `test/online_food_test.dart` (parsers, fake HTTP client, composite source, Nutrition tab flow). Found and fixed a real bug: the "Try again" button called `setState` with a closure returning a Future.
- [ ] **O5. Verify on a device:** camera permission prompt, scanning a real pack, airplane-mode behaviour. The live camera path can't be tested in CI.
- [ ] **O6. Before a public release:** add a short privacy policy stating that barcodes and search text are sent to Open Food Facts (and USDA if enabled), credit Open Food Facts (ODbL) in the app, and fill in the Play Store data-safety form. iOS needs `mobile_scanner`'s minimum iOS version checked in `ios/Podfile` (not buildable on this Linux machine).

---

# Round 8: feedback from first phone test (2026-12-19, built by reviewer)

Owner tested v1.0.0 on a real Android phone ("everything working good") and sent 9 suggestions. All done in v1.0.1 (build 2):

- [x] **1. Cleaner UI.** Workouts rebuilt: one **Start workout** button in the app bar, three plain tabs (Plan, Exercises, History), one wrapping row of library chips, muscle chips with counts, one "Level" menu. A fresh install shows a single "Set up your week" card instead of seven "Rest day" cards. Today greets by first name. Recomp's title no longer sits under the status bar.
- [x] **2. Quick-add button** is now a regular 56 dp circle (was a 96 dp rounded square).
- [x] **3. Protein suggestions** use everyday foods in a fixed order (egg, chicken breast, whey, paneer, soya chunks, tofu, Greek yogurt, curd, cottage cheese, tuna), never oily curries or fries. Added plain "Soya chunks, dry". Fallback: lean, non-oily, <=350 kcal foods.
- [x] **4. Start workout** sits where the "+" was, spelled out. "New routine" and "Starter splits" moved to the Plan tab.
- [x] **5. Exercise library 54 -> 398** (`tool/build_exercise_library.py`, public-domain free-exercise-db): 198 gym (all body parts), 48 home, 14 cardio, 10 warm-ups, 128 stretches, 24 advanced. Separate Cardio, Warm-up and Stretch chips. The cool-down in a session now gives one stretch per muscle trained (up to 5). The hand-written warm-ups and stretches got photos. Cardio can be planned; durations in minutes convert to seconds. Existing ids untouched, so saved plans and history still work.
- [x] **6. Tap again to clear:** muscle chips, level menu, food category chips, Learn filter and the Recomp goal now all toggle off on a second tap.
- [x] **7. "Advanced" showed nothing** because no exercise was marked advanced. Fixed with data (24 advanced), counts next to each chip/level, and an empty state with "Clear filters".
- [x] **8. Over-limit logging:** macro rings turn amber with "+N g over" (protein only past the top of its range); the log sheet warns before logging ("This puts you 180 kcal and 14 g fat over today's target. You can still log it."), and a short note follows after. Never blocks, never red.
- [x] **9. Progress moved into Profile** as a second tab (Settings | Progress). Bottom bar is back to 5 tabs.

Tests: 135 passing (new: exercise library integrity, Workouts screen, over-limit checks, protein suggestions, tap-to-clear, 5-tab shell, Progress in Profile).

Open / worth deciding:
- [ ] Cardio sessions log "seconds"; a minutes display in the session player would be nicer.
- [ ] Some stretches in the dataset are dynamic movements (e.g. Arm Circles). Fine for now; could be moved to Warm-up.
- [ ] Today screen is still dense (rings, 4 tiles, protein card, workout card). Candidate for a second clean-up once the owner says which parts feel busy.

---

# Round 9: feedback batch 2 (2026-12-19, built by reviewer, v1.0.2+3)

Owner's 11 requests, all done except the icon, which waits for the owner's choice (A, B or C, previews were shown):

- [x] **1. Type or tap values.** New `ValueAdjuster` (slider + - / + buttons + tap the value to type). Used for birth year, height, weight and goal weight in setup. Metric steps 1 cm / 0.5 kg; imperial 1 in / 1 lb. Typed values are clamped to the allowed range.
- [x] **2. Diet follows the goal week by week.** Logging a weight already re-runs BMR, calories, protein and water. Added: a **weekly check-in for everyone** (Progress tab) that compares 4 weeks of weight/waist/strength with the goal and offers "Eat N kcal more/less a day". Applying it stores `calorieAdjustmentKcal` (clamped +/-400) which `buildNutritionPlan` applies inside the same safety limits (deficit <= 25%, BMR/sex floor, never above maintenance on a cut or below it on a bulk, ignored under 18). Changing the goal resets the tweak.
- [x] **3. Goal weight at setup** (lose/gain): suggested default, live checks (wrong direction is blocked, BMI under 18.5 is blocked, warnings for very long journeys or gaining into overweight), "about N weeks" timeline, shown on the summary. Progress tab has a Goal weight card (progress bar, change, and "Maintain this weight" when reached). `lib/core/utils/goal_weight.dart`.
- [x] **4. Recomp overlapping the status bar:** fixed (SafeArea), and now moot because Recomp sits inside Profile under the app bar. A test checks it is below the Profile title.
- [x] **5. Recomp moved into Profile.** Bottom bar is now 4 tabs (Today, Nutrition, Workouts, Profile). Profile = header (picture, name, age/height/weight, kcal) + tabs Settings | Progress | Recomp.
- [x] **6. Cleaner and simpler:** one header on Profile, three plain tabs, no duplicate check-in cards, fewer controls per screen.
- [x] **7. Food quantity:** the log sheet now has a number control ("3 eggs", "1.5 cups", "2 pieces") derived from the serving label, quick 1/2, 1, 1.5, 2, 3 chips, and a typed weight in grams; all three stay in sync. `lib/core/utils/food_quantity.dart`. Egg label fixed to "2 large eggs (100 g)".
- [x] **8. Exercise library 398 -> 867** (every usable exercise in free-exercise-db except strongman): 614 gym, 101 home, 14 cardio, 10 warm-up, 128 stretch, 41 advanced. `python3 -I tool/build_exercise_library.py <exercises.json> --all`.
- [x] **9. Credit line** at the bottom of Settings: "Fit One v1.0.2 / Created by Noufal Najeem / (c) 2026 Noufal Najeem. All rights reserved." plus data credits. Version lives in `lib/core/app_info.dart`; a test fails if it drifts from pubspec.
- [x] **10. Profile picture:** tap the avatar for camera, gallery or remove. Stored privately on the phone, only the latest kept, removed by Delete all data.
- [ ] **11. App icon:** three options drawn (A dumbbell, B flame + pulse, C rings + dumbbell) in `/tmp/.../icons`. Not applied: waiting for the owner's pick. Then add `flutter_launcher_icons`, generate the Android adaptive icon and iOS set.

Bugs found by the new tests and fixed: text controllers disposed while a dialog/sheet was still animating closed (type-a-value dialog and food log sheet), "Delete all data" crashing when a photo folder was unavailable, the date provider's lifecycle listener not guarded.

## RELEASE BLOCKER: exercise photos
The exercise TEXT in free-exercise-db is public domain (Unlicense). The PHOTOS are not: the dataset README says "Do not assume they are public domain; review copyright ownership before using them in commercial or public-facing projects". Fine for the owner's own phone. **Before any Play Store / public release**, either get permission from the photo owners, replace them with your own or licensed images, or ship text-only with `--no-images` (the app falls back to an icon). Applies to the original 70 images too.

---

# Round 10: "Your diet" tab (2026-12-19, built by reviewer, v1.0.4+5)

Owner asked for a Nutrition tab that builds a diet from the profile and meals per day, suggests a safe pace, asks questions, lets the user choose foods per meal, helps complete a balanced diet (carb, protein, fat, fibre) and shows a disclaimer. Later: prefer everyday foods (rice, chapati, dosa, egg, chicken, fish, meat, soy, paneer, curd, moong dal, peanut, milk, banana, fruit).

**Nutrition now has 4 tabs:** Daily log | Food search | Your diet | Calculator.

- [x] **Pace first.** `DietPlanner.adviceFor` suggests lose 0.25 kg/wk (BMI 23-27.5), 0.5 kg/wk (BMI >= 27.5), gain 0.5 kg/wk (BMI < 18.5), maintain otherwise. Only 0.25 and 0.5 kg/wk are offered (about 250-500 kcal/day, WHO / ICMR-NIN 2024). Choosing a goal/pace in the wizard updates the profile, so Today, Progress and the calorie target all agree.
- [x] **Questions (6 steps):** health check + disclaimer, goal and pace, meals per day (3-6) and eating style (vegan / vegetarian / egg / non-veg), foods to avoid (dairy, nuts, gluten, soy, seafood, egg, beef, pork), foods you like (Kerala first), review.
- [x] **Safety gates.** Kidney disease or an eating disorder blocks the plan (see a doctor first). Pregnancy/breastfeeding and under 18 are held at maintenance. Diabetes, blood pressure, heart, thyroid and age 60+ get a "check this plan with your doctor" note. The disclaimer must be accepted and is repeated on the plan. This is general guidance, not medical advice.
- [x] **Plan builder (pure Dart, tested).** Per-meal templates, protein shared across meals (aim 20-40 g per main meal), realistic portions (gram caps per food group), half-serving steps, no food repeated in a day, fibre >= max(25 g, 14 g per 1000 kcal), fat 20-30% of energy. A tuning loop keeps calories within about +/-10% and protein near target.
- [x] **Everyday foods first.** `diet_catalog.json` marks 102 of 238 foods `common` (rice, chapati, puttu, idli, dosa, appam, oats, eggs, chicken, beef, fish, tofu, soya, paneer, dals, thoran/avial/sambar, banana and other fruit, milk, curd, peanuts...). The picker tries unused common foods first, favourites count as common, rare grains/greens (quinoa, barley, kale, tempeh...) are not chosen unless the user picks them. Tests require >= 90% of items to be common for every eating style.
- [x] **Edit and complete.** +/- portions, swap, remove, add (searchable picker, grouped by suitability), "Show different foods", "Rebalance portions" when targets change (e.g. after a new weigh-in), gap cards (calories, protein, carbs, fat, fibre) with one-tap suggestions and "Add to which meal?", balance checklist (veg at lunch/dinner, fruit, protein at each main meal, calcium, fibre, fat range), "Log meal" / "Log all" into the Daily log.
- [x] Plan is stored in Hive (`fitone_diet`), included in export, removed by Delete all data.

Files: `tool/build_diet_catalog.py`, `assets/data/diet_catalog.json`, `lib/core/models/diet_models.dart`, `lib/core/utils/diet_planner.dart`, `lib/core/providers/diet_providers.dart`, `lib/features/nutrition/diet/*`, tests `test/diet_planner_test.dart` (30, includes a 256-combination matrix), `test/diet_ui_test.dart` (16).

Bugs found by the new tests and fixed: Daily log header overflowed at 320 dp (kcal text + Add food button; now flexible), the +/- portion buttons were 40 px (now 48 px), a curly-braces lint in `online_food_service.dart`.

Known limits (honest):
- [ ] **Small vegetarian / vegan targets:** a 99 g protein target (small woman, high activity) cannot be met from food alone without supplements. The plan accepts 55% of target for veg/vegan (70% for egg/non-veg), shows the shortfall, and suggests the best foods to close it (soya chunks, tofu, paneer, dal, peanuts, whey if the user adds it).
- [ ] Nutrient data are from the bundled `foods.json` (rounded, generic). No micronutrients (iron, B12, calcium amounts) beyond the simple checklist.
- [ ] Not run on a real phone yet; layouts were checked in widget tests at 320/390 dp and 2x text.
- [ ] The photo-licence **release blocker** above still applies.

---

# Round 11: edit profile details (2026-12-19, v1.0.5+6)

Owner asked to edit name, weight, height and the other details after setup, with every calculation updating at once.

- [x] **Edit your details** screen (`lib/features/profile/edit_profile_screen.dart`), opened from the pencil in the Profile header or the first row in Profile > Settings. Edits name, sex, birth year, height, weight (tap +/-, drag or type), units, activity level, goal, pace and goal weight.
- [x] **Live preview** of the new calories, protein and water, with "+/- N kcal compared with now", before saving. Save is off until something changes, and off if the details are invalid.
- [x] **Immediate effect.** BMR, TDEE, calorie, protein and water targets, BMI, Today rings, notifications and the diet-plan "Rebalance portions" banner all derive from the profile provider, so one save updates everything. A new weight also adds today's entry to the weight trend.
- [x] **Consistency rules** (`lib/core/utils/profile_edit.dart`, pure, tested): blank name -> Athlete; weight/height/goal/pace changes drop the old weekly calorie tweak; maintenance clears the goal weight; lose/gain always keep a goal weight that points the right way (re-suggested if weight or goal change makes it wrong); under 18 shows the maintenance note.
- Tests: `test/profile_edit_test.dart` (20): rules, edit-and-save flow, header update, weight trend, unit switch, 320 dp at 2x text, tap-size guidelines.

---

# Round 12: owner's bug list from phone testing (2026-12-20, v1.0.6+7)

- [x] **1. Exercise list not showing.** The filters (search, five library chips, muscle chips, count) took the whole screen once the keyboard opened, leaving no room for the list. Filters now scroll with the list, and the library and muscle chips are hidden while typing. The in-workout picker is rebuilt (fixed height that follows the keyboard, search, library chips, count). Tests: small phone with the keyboard open.
- [x] **2. Add an exercise.** "Create exercise" in the Exercises tab and "Create new" in the picker: name, type (gym/home/cardio/stretch), muscle, reps or time, sets, rest, equipment, notes. Stored in `fitone_custom_exercises`, listed first, exported, removed by Delete all data. Save button is pinned so it is always reachable.
- [x] **3. Resume.** The session now stores exercise order, current exercise and part (warm-up / workout / cool-down). Resume skips the warm-up, opens the same exercise with the same clock and keeps the plan's set/rep targets.
- [x] **4. Timer starts at Start.** New sessions open on a ready screen (exercises, rest time, warm-up switch, "Start workout"). Nothing is timed or stored until Start. Pause / Resume timer added. The clock is now a live ticker (it used to redraw only when something else changed).
- [x] **5. Custom workout.** Start workout offers **Custom workout** (no plan, no day) above the plan list. Add any exercises, add sets, name it, and at the end save it as a routine. Opening a session and finishing with no sets offers to discard it instead of saving an empty workout (this was the source of the "0 sets, 0 kg" history entries; those are now hidden too).
- [x] **6. Calories.** `WorkoutCalories` (pure, 15 tests): MET values scaled by the person's own resting rate (Mifflin-St Jeor from weight, height, age, sex), per finished set from reps/seconds, load vs body weight, set type, rest time and the rest of the session time. Counted above resting so it does not double-count the daily target. Shown live in the session (total, per exercise, per set) and in the summary. Replaces the old "12 kcal per set" guess.
- [x] **7. History by day.** One card per day (Today / Yesterday / date) with workouts, minutes, sets and kcal; tap to open the day's workouts.
- [x] **8. Water.** Logging closes the sheet; the snackbar Undo still works.
- [x] **9. Settings last.** Profile tabs: Progress, Recomp, Settings.
- [x] **10. Eaten vs target.** "Eaten today" card on Today (protein, carbs, fat as `62 / 130 g`, bar, grams left or over) and the same caption under the Daily log rings.

Tests: 258 passing (new: workout_calories_test 15, workout_flow_test 15, water_sheet_test).

Notes:
- Calorie numbers are estimates (wearables differ by 20% or more).
- The cause of item 1 on the phone was inferred from the layout (no device logs); the fix and its test cover both keyboard-open cases.

---

# Round 13: Today layout, calories burned, water reminder times, haptics (2026-12-20, v1.0.7+8)

- [x] **1. Today layout.** First row is Water, Active, Weight (equal height, fits 320 dp at 1.6x text). Below it a full-width **Calories** card: kcal left or over, eaten / target, and protein, carbs and fat eaten against their targets. The separate "Eaten today" card was removed from Today (the widget stays for reuse).
- [x] **2. Burned calories chip.** The flame chip top right now shows total kcal burned today: walking (from steps and weight) plus finished workouts (`BurnedCalories`, pure, tested). Tap for the split. Workout history and summary already show kcal per workout and per day.
- [x] **3. Water reminder times.** Settings > "Set reminder times": interval (30 min to 3 h), first reminder hour and last hour, at least a 2 h window. Saved at once and rescheduled. Slots are now anchored to the first hour, run today and tomorrow (up to 12), and tomorrow's still go out once today's goal is met. Evening-summary text shows the real time.
- [x] **4. Haptics.** One `Haptics` helper (guarded, never throws) used by every existing and new call: water, food log, start session / Start workout, set done, finish, save exercise, save profile, weight. Settings > "Haptic feedback" switch (default on, stored).
- [x] Accessibility: the burned chip has a 48 px tap target.

Tests: 274 passing (new: round13_test 16).

Notes:
- Walking kcal uses 0.04 kcal per step scaled by body weight; workout kcal is net of resting burn. Both are estimates.
- Reminders still need the app opened now and then (Android may drop scheduled alerts after a reboot until the app starts).

## Round 13b: Today intake design (v1.0.8+9)

- [x] The intake card moved **above** Water / Active / Weight and is now four equal rings (Calories, Protein, Carbs, Fat): target on top ("of 104 g"), eaten inside the ring, "left" or "over" below, and kcal left in the header. Ring colour turns to the warning colour when over.
- [x] Water and Weight tiles got a second line (water goal, goal weight) so the three tiles line up with Active.
- [x] Small phones and large text: captions shrink inside a fixed-height line, so the rings stay level. Test added: four rings same size and same top.
- [x] (v1.0.9+10) No box around the four rings; rings 5% smaller so the gaps between them are wider; "kcal left" right-aligned in the header.
- [x] (preview, not yet built) Calories is now one straight bar across the width (kcal left in the header, "885 eaten" and "of 2,483 kcal" under the bar); Protein, Carbs and Fat are three equal rings below it.
- [x] (preview) Units (ml, min, kg) now sit right next to the number in the Water / Active / Weight tiles; 'est.' moved next to the distance.
- [x] (preview) Over-goal state (calories bar, rings, macro lines) uses the theme's red (colorScheme.error) instead of the yellow/orange warning colour.
- [x] Palette review: 10 alternatives previewed, owner kept the current Ember palette (no colour change). v1.0.10+11 packages the calories bar + three rings, inline units and red over-goal.
- [x] Clean-up (v1.0.10): removed the unused old 'Eaten today' card and helpers, the replaced reminder check and its test, old APKs and scratch previews. 272 tests.

## Round 14: Today rings, Nutrition, Guide, alerts (v1.0.11+12)

- [x] **1. Alert sound and vibration.** Water reminders play a water-drop sound with a double tap vibration; the move (idle) alert plays a three-note chime with a long-short-long vibration. Both channels are high importance (heads-up). Android freezes a channel's sound when it is created, so the channels are new (`fitone_water_v2`, `fitone_idle_v2`) and the old silent ones are deleted at start. Sounds are `res/raw/water_drop.wav` and `move_chime.wav`, kept from resource shrinking by `res/raw/keep.xml`. iOS keeps the default sound (a custom one needs the file added to the Xcode project).
- [x] **2. Today rings.** Protein, Carbs and Fat rings are gone from Today. Below the calories bar, Water, Active and Weight are now three equal rings (value and unit inside, goal on top, one line under). Weight ring = progress from first weigh-in to goal weight. Water has a "+ 250 ml" quick-add button under its ring (48 dp touch area).
- [x] **3 and 5. Nutrition.** The "N g protein to go" card moved from Today to the bottom of Nutrition > Daily log (shared `ProteinToGoCard`). The old "Protein goal ... / Why this number / Close the gap" block at the top is removed, and the calories and macro section lost its box.
- [x] **4. Meal-aware Add food.** The button shows "Log breakfast / lunch / dinner / snacks" under "Add food", from the time of day (`MealSlot.forHour`).
- [x] **6.** Removed the "Edit your details" row from Settings; the pencil next to the name is the one way in.
- [x] **7. Guide tab.** Profile has a fourth tab, Guide: how to use Today, Nutrition, Workouts and Profile, what every setting does, and the Learn & guides entry (moved here from Settings).
- [x] **8. Daily summary.** Today has a Today / Daily summary switch. The summary lists steps, distance, active time, calories eaten, burned (walking and workouts), net, meals, protein, carbs, fat, water, today's workouts and latest weight.
- [x] **9. Optimise.** Accelerometer movement now updates state at most every 10 s (it used to rebuild Today on every sensor sample while walking). Idle detection works in whole minutes, so nothing is lost. Not done on purpose: R8 minify/resource shrinking (can break notification plugin reflection, cannot be tested without a device).

Tests: 283 passing (new: round14_test 12; round13 tests for the old tiles replaced).

## Round 14b: summary section, bigger Nutrition rings, folding meals (v1.0.12+13)

- [x] Nutrition macro rings are the same size and layout as the Today rings (shared `StatRing`, new `MacroRingsRow`): name and "of 130 g" on top, grams inside, "left / over / Goal met" below.
- [x] The Today / Daily summary switch at the top is gone. Daily summary is now one card under the rings on Today. It opens a screen with a day picker (today and the six days before it, one week) and the same sections for the chosen day. Past days come from saved food, water, steps and workouts; nothing is deleted, so a week of history is always there. Pure logic in `DaySummary` (unit tested).
- [x] Nutrition order: calories, rings, "N g protein to go" card, meals, then the "Complete protein today" card last.
- [x] Meals fold: each meal with food is one line (name, item count, kcal, arrow). Tap to show the foods, tap again to hide. Swipe to delete still works inside. Folded by default. Meals with no food keep the "Add food" button.

Tests: 294 passing.

## Round 15: theme by time, alarm alerts, workout polish, wider food search (v1.0.13+14)

- [x] Dark/light can switch by time of day (Settings > Switch by time of day, Dark from / Light from). Pure `ThemeSchedule` with tests.
- [x] Alarm-style water and move alerts (alarm volume, repeat until tapped, exact timing where allowed), with an on/off switch and a "Test the alert" row.
- [x] Workouts: This week shows only today, with an expand/collapse button.
- [x] App-bar "Start workout" removed; round 56 dp Start button at the bottom right, like the + on Today.
- [x] Set card rebuilt: captions above kg/reps steppers, stacks on narrow phones; no overflow at 320 dp with 1.3x text (timer row, exercise header, Sets header, This week header fixed too).
- [x] New exercises start with one set; Add set adds more.
- [x] Name fields (workout, routine, exercise, day label, profile name) open a pop-up with Done, so no caret is left blinking.
- [x] Body-part chips plus search wherever an exercise is chosen (picker, routine builder).
- [x] kg/reps fields close the keyboard on Done or a tap outside; tapping empty space anywhere ends typing.
- [x] Weight ring on Today: losing weight starts full and empties toward the goal; gaining starts empty and fills.
- [x] Food search: 67 new dishes and drinks (mandi, kuzhimandi, alfaham, shawarma, avil milk, Sharjah shake, falooda, juices, biryanis, kothu parotta...). Online search adds the Open Food Facts text index and retries with other spellings and English names; results are de-duplicated.
- Not changed: onboarding name and custom-food name are still plain fields; "Save as routine" keeps its own dialog field. USDA search still needs a build-time key.

## Round 16: watch/band data, Bluetooth sensors, meal builder, USDA key (v1.0.14+15)

- [x] Health Connect / Apple Health: read-only heart rate, resting heart rate, sleep and distance added (manifest `READ_HEART_RATE`, `READ_RESTING_HEART_RATE`, `READ_SLEEP`, `READ_DISTANCE`; also the missing `READ_EXERCISE` that workout reads already needed). Platform-correct types (iOS distance = walking/running, sleep session Android only).
- [x] `HealthVitalsSnapshot` (all nullable, impossible values dropped), stored per day, synced on launch/resume with the step sync when Health is granted. Shown on Today (Active ring sheet) and Progress with an honest empty state.
- [x] Bluetooth: `flutter_blue_plus`, Android 12+ scan/connect (neverForLocation) and Android 11- legacy permissions, iOS `NSBluetoothAlwaysUsageDescription`.
- [x] Pure parsers for Heart Rate Measurement 0x2A37 (uint8/uint16, contact, energy, RR) and Weight Measurement 0x2A9D (kg/lb, timestamp, user, BMI/height, unsuccessful), plus HR zones and stats; unit-tested.
- [x] `BleGateway` interface (real / unavailable / test fake), `bleDevicesProvider` with scan, connect timeouts, drop detection, last-device reconnect and forget.
- [x] Settings > Connected devices sheet; live pulsing BPM + zone pill in the workout; average/peak heart rate saved on the session and shown in the summary; live scale reading with one-tap save in Log weight.
- [x] Meal & diet builder: Manglish search over the whole catalog, category chips, badges, add many foods, servings 0.5x-8x, oil level, running totals and protein status, Log to today or Save as diet meal. `SavedMealPlan` / `DietMealItem` in Hive, `dietPlansProvider` (save, delete, one-tap log).
- [x] My diet meals section on the Daily log (Log / Edit / Delete with undo); "Build meal / add multiple" on every meal card.
- [x] USDA: key can be typed in Settings (checked against USDA on save), else the build-time key; search moved to POST so mixed dishes (FNDDS) are included.
- [x] Progress chart card headers wrap instead of overflowing.
- Not verifiable here: real Health Connect / HealthKit data and real Bluetooth devices need a phone; USDA could not be called without a key.
- [x] Settings switches: "Watch and band data" (off stops reading and hides sleep/heart rate) and "Bluetooth devices" (off disconnects, blocks scanning, hides the devices tile, heart rate pill and scale reading).
- [x] Your diet: "Does it fit my diet?" search over every food, with a Fits / Sometimes / Not for your diet verdict and plain reasons (pattern, avoided foods, fried/sweet, diabetes/heart/blood pressure notes, portion size), good points, and Add to a diet meal for planner foods. Pure `DietCompatibility` with tests.
- [x] My diet meals moved under the meal log; shows the newest one, the rest fold behind an arrow ("Show N more").
- [x] Build fix: flutter_blue_plus 1.x compiled against Android 33; its compileSdk is raised to 36 in android/build.gradle.kts.

## Round 16b: USDA key protection (v1.0.15+16)

- [x] The key is not built into the APK. It is typed once in Settings and stored encrypted with `flutter_secure_storage` (Android Keystore AES-GCM / iOS Keychain), not in the Hive database; a plain-text key from v1.0.14 is moved and deleted on first launch.
- [x] Settings shows only the last 4 characters; the field is obscured and never pre-filled; an empty Save keeps the key, only "Remove key" removes it.
- [x] Sent only to api.nal.usda.gov over HTTPS in the `X-Api-Key` header (not the URL); excluded from Export data and from Android cloud backup / device transfer (backup_rules.xml, data_extraction_rules.xml).
- Note: USDA FoodData Central returned "400 Bad Request" for every request on 2026-12-20 (the key itself is accepted by api.data.gov); the app treats that as "no USDA results".

## Round 17: reliable reminders, simpler settings, Health Connect check, strength list (v1.0.16+17)

- [x] Reminders were unreliable: inexact scheduling (Android can delay hours), only 12 water slots scheduled ahead, tz.local left at UTC (daily/weekly repeats at the wrong hour), and no battery exemption. Now: exact-while-idle with inexact fallback, 40 water slots (3 days), phone time zone set, rescheduling debounced and no longer triggered by every step.
- [x] Reminders are normal notifications with the phone's default sound (channels v3; custom sounds, alarm style and "Test the alert" removed; old channels deleted).
- [x] One-time "Let reminders reach you" sheet after install/update: notifications, on-time reminders (exact alarms), no battery limits, physical activity, Health Connect; also in Settings > Reminders not arriving?
- [x] Daily summary (was "Evening summary"): 10 PM, repeating daily.
- [x] Settings regrouped: Display, Goals, Reminders, Watch and devices, data. "Health Connect and Apple Health" and "Watch and band data" merged into one Health Connect switch (off stops every Health read), with Sync now and "What Health Connect shares".
- [x] Health Connect check: per type, records in the last 2 days, latest value/time and source app; heart rate now reads raw readings (latest with time, average, range, count, source) instead of a single day average, so one stale value is visible as such.
- [x] Quick add: Log food opens Food search with the keyboard up; Start workout opens the Start choices at once.
- [x] Every message bar has a close (X) button (theme-wide).
- [x] Exercises: "Strength training" chip lists gym and home strength exercises (no jumps or sprints), grouped by body part with counts.

## Round 17b: built-in USDA key (v1.0.17+18)

- [x] `tool/package_apk.sh` builds the USDA key in with `--dart-define=USDA_API_KEY`, read from `$USDA_API_KEY` or `~/.config/fitone/usda_api_key` (outside the project, mode 600), so the key never sits in the source. A key typed in Settings still overrides it; the dialog says "built in" and shows no Remove for the built-in key.
- Note: a built-in key can be extracted from the APK by a determined person. It only gives read access to public USDA food data; if abused, get a new key, put it in that file and rebuild.

## Round 18: heart rate graph, 5-minute Health refresh (v1.0.18+19)

- [x] Health is re-read every 5 minutes while the app is open (timer stops in the background, restarts on resume), plus on launch, resume and Sync.
- [x] Heart rate graph for today (5-minute averages, gaps over 30 min break the line) on Today (Active sheet) and Progress; the series is stored with the day's vitals.
- [x] When the newest reading is 15+ minutes older than the sync, the panel says the watch app has not sent newer readings to Health yet (Health Connect only has what the watch app writes; Noise writes in batches).

## Round 19: goal pace fix, step double counting, welcome screen, Ask Fit One (v1.0.19+20)

- [x] Gain muscle showed weight-loss paces ("max 25% cut") and allowed +650 kcal/day. Paces are now goal-specific (`GoalPace.optionsFor/labelFor/kcalFor/fitFor`): lose -0.25/-0.5/faster (capped at 25% of TDEE), gain +0.25/+0.5 only (surplus capped at 500 even for old saved data). Weeks-to-goal uses the same numbers. Changing the goal in Edit profile also moves the Recomp goal (lose = cut, gain = lean bulk, maintain clears it).
- [x] Steps were phone + watch: the pedometer baseline continued from the displayed total (which included Health steps). Phone, Health and manual counts are now separate (`StepSources`): shown = max(phone + manual, best single Health app), with the source named; Health uses the single app with the most steps (Fit One's own records ignored) so two apps logging the same walk are not added. New baseline key; older saves are migrated.
- [x] Full-screen welcome page on first open (logo, what the app does, Get started); setup steps now count 1 to 5. The page view is keyed so the header appearing does not reset it.
- [x] Ask Fit One: robot button at the top left of Today opens an on-device assistant (rule-based, no internet) that answers from today's data: summary, calories, protein, carbs, fat, what is short or over, steps to go, water, heart rate (latest/highest/lowest/resting), sleep, workouts, weight, fattiest and biggest meal, and food suggestions that fit what is left.

- [x] v1.0.20: Ask Fit One button moved to the top right, above the burned-calories chip; the greeting has the full width again.

- [x] v1.0.21: main step count is the phone's live sensor (plus manual steps); watch steps from Health are shown beside it in Steps and movement (with app name and sync time), never added. Only a phone without a step sensor falls back to the watch count. Health source name is saved with the day.

- [x] v1.0.22: main steps = watch steps at the last Health check + phone steps since that check (live, reset at every check, phone total wins if higher). Fixes 0 steps when the phone sensor starts counting late. Labels say "checked" (when Fit One read Health) vs "measured" (when the watch took the reading). Heart rate graph no longer draws the last hour label twice.

## Round 20: workout screen like a log, recent foods, keyboard room (v1.0.23+24)

- [x] Saved routines have an Edit (pencil) button: name, exercises, days and time; keeps the id, completed count and planned sets/reps for exercises that stay.
- [x] Kerala quick combos removed from the Daily log; "Recent foods" chips (last 10 distinct foods logged, refreshed as you log) open the amount sheet for one-tap re-logging.
- [x] Keyboard no longer hides the amount field and steppers in the food log sheet; the weekly plan exercise picker and the diet food picker also make room for the keyboard.
- [x] Workout sets are compact rows (SET | PREVIOUS | KG | REPS | check), green when done; tap the set badge to change type (W/D/F), tap Previous to copy last time, swipe left to delete. RPE chips removed; per-set kcal removed (a quiet flame + number per exercise, total at the end); weight-step steppers and their setting removed.
- [x] Main actions moved into a bottom bar (previous, Add exercise, Next exercise / Cool-down / Finish); Add set is a full-width button under the sets; Swap and Reorder are in the exercise's menu. Rest timer is a slim row.
- [x] Name fields are inline text boxes again (no pop-up); Done or tapping elsewhere closes the keyboard and cursor.

## Round 21: food log for any day, edit logged food, summary advice, workout log page (v1.0.24+25)

- [x] Progress: the Log weight button had no space above the Goal weight card; it now sits in a "Your progress" header row with a gap below.
- [x] Daily log empty state: "Log snacks" (filled) was taller than "Build a meal" (outlined). Both are now 48 dp, side by side, equal width.
- [x] Food sheet: amounts below 0.5 or in between could not be entered. The amount is now a text box that takes 0.25, 1/4, 1 1/2 or ½ (`FoodQuantity.parseAmount`), chips add 1/4 and 3/4, and the − / + step is a quarter serving.
- [x] Muesli was missing: added plain, fruit and nut, high protein, muesli with milk, cornflakes and cornflakes with milk (aliases musli, museli, corn flakes).
- [x] Custom food sheet: Save went under the phone's navigation bar. The sheet is now inside a SafeArea.
- [x] Logged food can be edited: tap it (pencil shown) to change the amount, meal or day, or Delete from log; a hint under the meals says "tap a food to change it or swipe it left to delete".
- [x] Previous logs: arrows and a date button on the Daily log step to earlier days; the date opens Food log history (every day logged with kcal and protein, or pick a date).
- [x] Food can be logged to another day: the food sheet has Today / Yesterday / Other day (a food eaten at 11:58 PM can still go to that day after midnight). Past-day logs get a typical time for the meal; ids come from the clock so two logs never clash.
- [x] Workout: every exercise is on one page with its sets and Add set (no more one exercise at a time). The bottom bar has Add exercise and Finish workout (no separate cool-down step; the summary after Finish suggests stretches for the muscles trained, with hold times); each exercise's menu swaps, reorders or removes it; Discard workout is in the top menu.
- [x] Exercise search ranks the exact name, then names starting with the words, then names containing every word, then muscle or equipment (`ExerciseSearch`), in the library, the routine builder, the exercise picker and the day plan editor.
- [x] Routine builder: the keyboard covered the sheet. It now pads for the keyboard and, while typing, shows only the search and results or the name and Save.
- [x] Summary with suggestions on Progress: Today and This week (7-day averages over days with food logged), with what to improve: protein still to eat (as eggs, chicken or whey), water in litres and glasses, steps and minutes to walk, fat or carbs over target, calories over or far under, and workouts this week (`SummaryAdvice`).
- [x] Build a meal: each chosen food has an amount box (0.25 to 8 servings, typed or − / +); with the keyboard up the sheet shows only the field being typed in (the name field no longer disappears while typing it).
- [x] Message bars with Undo stayed until closed (this Flutter version makes bars with an action persist). They now hide after 5 seconds (`persist: false`).
- [x] Running workout bar above the tabs: name, live time ("12min 34s"), next exercise, tap to go back, trash to discard. The workout's down arrow minimises it.
- [x] Workout clock keeps running while minimised or out of the app (`WorkoutSession.lastTickAt`, `advanceClock` carries part seconds so it never drifts; gaps over 3 hours are not counted). Pause stops it.
- [x] Leaving the app during a workout shows an ongoing notification with a running timer and the next exercise, plus a reminder after 20 minutes; tapping either opens the workout. Both are removed on return or finish.
- [x] Plan tab simplified: Start empty workout, Today's plan, Routines (New routine, Starter splits), My routines (n) as cards with their exercises and a Start routine button; This week below.

## Round 22: steps sheet, summary folding, routine page, equipment variants, online exercises (v1.0.25+26)

- [x] Steps and movement: the sheet did not scroll, so Sync with Health was cut off under the phone's bar. It now scrolls inside a SafeArea. A watch that reports a device id (e.g. "J4455ea6fd3e...") is shown as "Watch" instead of the code (`HealthVitalsMath.looksLikeId`).
- [x] Workout summary: the exercise breakdown was very long. Each exercise is one line (done sets, reps, kg) that opens to its sets; "Show all sets" / "Hide all sets" toggles every card.
- [x] New/Edit routine: the keyboard still hid the results in the bottom sheet. The builder is now a full-screen page that shrinks above the keyboard; while searching only the search box, body-part chips and results show.
- [x] Plan: Starter templates section and the big Start routine buttons removed; routine cards have a small Start button; the round Start button is back at the bottom right.
- [x] 30 equipment variants added (overhead triceps extension with cable bar, barbell, EZ bar and dumbbell; straight-bar pushdown; EZ preacher/reverse curl; cable flies high-to-low, middle and low-to-high; pec deck; MAG grip wide/medium/close lat pulldowns and rows; landmine T-bar row; rope face pull; single-arm cable lateral raise; machine shoulder press; hack squat; cable kickback and woodchopper), each with steps and the picture of the closest existing exercise.
- [x] Exercise search understands gym spellings (dumbell, z bar, curl bar, tricep, flyes, pull down, push up...).
- [x] Search online: the exercise picker and the routine builder offer "Search online" (free wger.de database, no account or key; only the typed words are sent). Results show muscle and equipment; adding one saves it to My exercises (`WgerParser`, `WgerExerciseSource`, network errors shown in plain words).

## Round 23: keyboard flashing on search (v1.0.26+27)

- [x] New/Edit routine (and Build a meal): tapping the search box made the keyboard flash open and shut, so nothing could be typed. Cause: when the keyboard opened, the fields above the search box were hidden, which moved the box to a new place in the layout; Flutter rebuilt it as a new box, focus was lost, the keyboard closed, the fields came back, and so on. Both search boxes now have a GlobalKey so they stay the same box. Regression tests raise the keyboard after tapping and check the box keeps focus and accepts typing (verified failing without the fix).

## Round 24: compact food sheet (v1.0.27+28)

- [x] The food log sheet needed scrolling: Day and Meal chips wrapped to two lines and every section had large gaps. Day, Meal, Oil and Servings are now one labelled line each that swipes sideways; title, note (2 lines max) and gaps are smaller; the amount box, − / + and the weight box share one row; Delete (when editing) is an icon next to Save changes. The whole sheet fits a 390 x 844 phone with room to spare (test checks Log food is on screen without scrolling).

- [x] v1.0.28: the compact food sheet felt too cramped. The earlier layout is back (section titles, big amount box with − / +, full-width weight box, Delete under Save changes); only the chip lists changed: Day, Meal, Oil and Servings are each one line that swipes sideways instead of wrapping, so the sheet still fits on a normal phone without scrolling.

## Round 25: open a routine to reorder and edit, search that stays (v1.0.29+30)

- [x] Tapping a routine card (or its Start) opens the routine before the timer starts: every exercise with a drag handle to change the order (saved straight to the routine), remove (X), Add exercise, and an Edit (pencil) button at the top that opens the routine editor and shows the result here. Week-day plans and templates have no Edit here.
- [x] Routine builder search: tapping a result closed the keyboard and the page jumped back to the name and days, so every pick needed another tap on search. Search mode now lasts while the box has focus or text; picking results keeps the list in place, and the X in the search box leaves search mode. Save stays visible while the keyboard is closed.
- The routine editor moved to `routine_builder_page.dart` (`showRoutineBuilder`) so the Plan tab and the routine view share it.

## Round 26: smarter Ask Fit One, new robot, routine editor with its own search page (v1.0.30+31)

- [x] Ask Fit One learned (all on the phone, no internet): food lookup with kcal/protein/carbs/fat, whether it fits today and a Log button ("calories in porotta", "is puttu healthy"); exercise how-to with steps, muscle, equipment and level ("how to do a lat pulldown"); what to train today (today's plan, or the muscle with the fewest sets in 7 days, with 3 exercises); last workout; best lifts; BMI with Asian cut-offs, BMR and maintenance; weeks to goal at your pace; yesterday; this week with advice; what to improve today (Summary advice); 20 fitness and nutrition facts (protein needs, Kerala protein foods, whey, creatine, fat loss, muscle gain, belly fat, cardio vs weights, soreness, rest, warm-up, plateau, sleep, water, fasting, sugar, alcohol, Kerala food tips, coffee, steps); app help (logging, past days, editing food, routines, Health Connect, reminders); "add 500 ml water" with a Log button; thanks and motivation (`CoachEngine.answer`, `CoachKnowledge`).
- [x] Chat redesign: header with the robot and an offline/privacy line, New chat, a welcome card with six topic tiles (Today, Improve, Food, Workout, Week, Body) and sample questions; bot messages with a small robot avatar; answers with a title, number tiles, bullet rows and action buttons (log water, log food, open food search, workouts, progress); follow-up chips change with each answer; a short typing indicator (off with reduced motion). The food and exercise lists start loading when the chat opens.
- [x] New robot icon (`RobotIcon`, drawn in code, theme colours): antenna, head with eyes and a smile, body with a chest light, arms with hands (right arm can wave) and legs with feet; used on Today and in the chat.
- [x] Routine editor: searching hid the name and days and the page jumped. Now the editor keeps name, days and time fixed; the exercises show folded to one line (tap to open the numbered list with remove); "Add / edit" opens a full-screen Add exercises page (search, body-part chips, results to tick, Search online, Done (n)), so the search gets the whole screen and nothing jumps.

## Round 27: routine view and editor polish, robot everywhere and lifting (v1.0.31+32)

- [x] Routine view showed the name twice (top bar and a heading). The heading is gone.
- [x] Routine name has a tick button on its left: it saves the name of an existing routine at once ("Name saved"); Done on the keyboard does the same.
- [x] The folded exercise line reads "first exercise + 7 more" (the count never truncates).
- [x] The open exercise list in the editor has drag handles to change the order (numbered 1, 2, 3... as you go).
- [x] Ask Fit One button now sits at the top right of Nutrition, Workouts and Profile as well as Today, and the robot lifts dumbbells (two slow lateral raises every 5 seconds); it stays still when the phone's animations are off (`AnimatedRobotIcon`).

## Round 28: powerlifter robot, 3-second Undo with countdown, routine screens restyled (v1.0.32+33)

- [x] Robot animation: a barbell pressed overhead, powerlifter style (wide grip, elbows out, up 0.8 s, hold above the head 1.2 s, down 0.8 s, rest), every 5 s; still when the phone's animations are off.
- [x] Undo messages (water logged, food removed, diet meal deleted) close after 3 seconds instead of 5 and show a ring with a 3, 2, 1 countdown (`UndoCountdown`, `undoSnackBarDuration`).
- [x] Edit routine / New routine restyled like the other screens: title in the top bar, a Details card (name with the tick, schedule with time and days), an Exercises card (count, Add / edit, folded "+ N more" line or the reorderable list), and Save in a bottom bar.
- [x] Add exercises restyled: each result is a card with muscle · equipment · level and an Add / Added button; added ones get an orange outline; the whole card toggles. Online results use the same cards.

## Round 29: exercise pictures that move, rest alert and pinned rest, split-jerk robot (v1.0.33+34)

- [x] Exercise pictures in Add exercise (during a workout), Add exercises (routines), the routine view and each exercise in a workout. With two frames (start and end of the movement) they switch every 0.9 s like a GIF; still when the phone's animations are off (`ExerciseThumb`). Second frames for 829 more exercises came from free-exercise-db (public domain) with the reusable `tool/add_second_frames.py` (320 px, about 9 MB in total); 875 of 897 exercises now move.
- [x] Rest finished: two strong vibrations and the rest bar turns green with a bell and "Rest over. Next set!" for 5 seconds (OK closes it); the rest notification still fires when the app is in the background.
- [x] The rest bar is pinned under the workout timer and no longer scrolls away.
- [x] Robot animation: a split jerk. It dips, steps the front foot forward (bigger, lower foot) with the back heel up, drives the barbell overhead, holds, and steps back.

## Round 30: still exercise pictures, chat greetings and follow-ups (v1.0.34+35)

- [x] Exercise pictures are still again (first picture only, no frame switching); the 808 second frames downloaded in round 29 were deleted and removed from the exercise list, so the APK is back to its earlier size. `tool/add_second_frames.py` stays for later use.
- [x] Ask Fit One greets: the chat opens with "Good morning/afternoon/evening, <name>! 👋", and "hi", "hello", "hey", "good morning", "namaskaram" get a greeting with a one-line status of the day. Small talk: "how are you", "who are you", "bye"/"good night", "ok"/"thanks". ("which" no longer counts as "hi".)
- [x] Conversation memory: each answer records what it was about (topic, food, exercise) and the next question can follow on: "what about porotta" / "what about face pull", "is it healthy", "log it", "and yesterday?", "this week?", "tell me more" (`CoachEngine.answer(..., previous:)`). All on the phone, no download, no APK size change.

## Round 31: Smart chat with Qwen3 0.6B on the phone (v1.0.35+36)

- [x] Smart chat: Qwen3 0.6B (LiteRT-LM, Apache 2.0) through `flutter_gemma`. The model is not in the APK: it is downloaded after install (586 MB, one time) from Settings > Smart chat or the "Get Smart chat" banner in Ask Fit One, with progress, Cancel, Try again and Delete (`smart_chat_service.dart`, `smart_chat_provider.dart`).
- [x] Grounded answers: the rule engine works out the facts first (your calories, the food's macros, the exercise steps) and the model only words them; it is told to use only those numbers. The number tiles and buttons from the facts stay under the model's text (`SmartChatBrain`).
- [x] Model features in the chat: streamed replies, multi-turn memory, system instruction with today's snapshot, "Show thinking" (Qwen3 reasoning, folded box), function calling (today, week, food look-up, exercise how-to, workout suggestion, log water, open a screen; actions become buttons the person taps), Stop, Retry, Copy, New chat (clears the model's memory), "Detailed answers", replies in English, Malayalam or Manglish.
- [x] Falls back to the quick rule answers when Smart chat is off, not downloaded, unsupported (desktop, tests) or when the model fails or times out ("Quick answer" label).
- [x] Android: foreground-service permissions for the background download and the optional GPU library entry; settings saved in Hive; storage calls guarded.
- [x] Tests: `test/smart_chat_test.dart` (18) with a fake engine: prompt and tools, download/cancel/error, streaming, thinking, tool buttons, fallback, Stop, settings card.
- [x] APK size: flutter_gemma ships MediaPipe, embedding, RAG and image engines that Fit One does not use; they are excluded in `android/app/build.gradle.kts`, leaving only LiteRT-LM (about 21 MB). arm64 APK 76.5 MB (was 50.4 MB; 193 MB before the excludes). R8 `-dontwarn` lines in `android/app/proguard-rules.pro`.
- [x] Older-phones (32-bit) APK: no LiteRT-LM build exists for 32-bit ARM, so Smart chat shows "needs a 64-bit Android phone" and the quick answers keep working.

## Round 32: cleaner chat design (v1.0.36+37)

- [x] Header: one compact row with the robot, "Ask Fit One" and a status line ("Smart chat on this phone" or "Works offline"); New chat (pen icon) and Smart chat settings. The disclaimer moved under the message box.
- [x] Empty chat: centred robot and greeting, the Smart chat offer as a slim card, six compact topic tiles and "Try asking" pills, instead of a long welcome bubble and a permanent chip row.
- [x] Answers read like a page: no bot bubble, small robot beside the text, body text at 16, numbers in one facts card (title and values), action buttons, quiet Copy and Retry icons; "Quick answer" only shows when the model was replaced.
- [x] Thinking is a quiet "How I worked it out" line that opens to the reasoning with a side rule.
- [x] Follow-up chips appear only under the latest answer.
- [x] Message box: rounded pill that grows to 4 lines, round send arrow inside; a dark round Stop button while a reply is written.
- [x] New messages fade and lift in once (200 ms), still with reduced motion. Checked in light and dark, 320 dp at 1.3x text.

## Round 33: Smart chat answers broken by reasoning marks (v1.0.37+38)

- [x] Bug (seen on a phone): answers showed `<|channel>thought ... <channel|>` around every word. LiteRT-LM marks Qwen3's reasoning that way, but flutter_gemma only parses it for Gemma models, so the reasoning and the marks landed in the answer. New `ThoughtSplitter` (`smart_chat_service.dart`) splits the stream into answer and reasoning, also for `<think>` tags and marks split across chunks; `SmartChatBrain.clean` strips any leftover marks.
- [x] Reasoning shows only in "How I worked it out" when "Show thinking" is on. With it off, the dots stay; if the model reasons for more than 1,200 characters without answering, it is stopped and the quick answer is shown ("Quick answer").
- [x] Any failure now also stops the model on the phone (leaving the stream did not end the generation).
- [x] Tests: splitter cases (per-token marks as on the phone, split marks, think tags, stray marks) and the reasoning budget.

## Round 34: Qwen removed, built-in coach upgraded (v1.0.38+39)

- [x] Smart chat (Qwen3 0.6B, flutter_gemma) removed completely: dependency, service, provider, prompt code, settings card, chat streaming UI, Android foreground-service permissions, GPU library entry, Gradle excludes and R8 rules. Phones that downloaded the 586 MB model get it deleted once at start-up (`LegacyCleanup`).
- [x] Understanding: typo fixing for the words the coach listens for ("protien", "calroies"), Manglish intent words (ethra, kazhichu, innale, bhaaram), amounts ("2", "half", "150 g", "3 eggs" against a "2 eggs" serving), plain foods over dishes ("rice", "egg", "chicken"), familiar exercises over odd variants ("bench press" is the barbell bench press), two questions in one message, and "did you mean" chips instead of a help dump.
- [x] New skills (`coach_skills.dart`, pure and tested):
  - Food: calories for an amount, compare two foods with a goal-aware pick, find foods (high protein, vegetarian, vegan, low calorie, low carb, high fibre, under N kcal, N g protein, Kerala, snacks, breakfast), meal idea for what is left today that favours foods you log.
  - Logging from a sentence: "log 2 chapati for dinner" / "I ate 3 eggs" logs in one tap with Undo; "my weight is 74.2" / "I weigh 165 lbs" saves the weight.
  - History: what you ate on a day or meal (last 7 days), "how many eggs did I eat this week", last time and best set for an exercise with progress, weight trend with weeks to goal.
  - Numbers: one-rep max with training weights, calories burned for 30 activities, minutes to burn off a food, steps and calories, kg/lb, cm/ft, km/miles, BMI for given numbers.
  - Workouts: exercises by muscle and equipment (biceps, triceps, glutes, hamstrings, calves, lats, traps, forearms...), home workouts, alternatives to an exercise.
- [x] Knowledge: 28 more facts (rice at night, eggs and cholesterol, pre/post workout food, splits, beginners, pain, diabetes, cholesterol, BP, cramps, stretching, Ramadan, monsoon, Gulf heat, over 40, skinny fat, cheat meals, night shift and more); fact keywords now match at the start of a word ("rain" no longer matches "train").
- [x] Faster replies (180 ms typing beat, was 450 ms). How-to steps trimmed to one sentence each. Copy only on answers, not on the app's notes.
- [x] Tests: `test/coach_skills_test.dart` (24) covers understanding, every skill, the cleanup, and one-tap log, Undo and weight save in the chat.

## Round 35: custom split, notification chime, robot hello, Walk ring (v1.0.39+40)

- [x] Starter weekly splits: "Build your own split" opens a Custom split page. Each weekday gets a one-line row of focus chips (Rest, Push, Pull, Legs, Upper, Lower, Full body, Chest, Back, Shoulders, Arms, Core, Cardio, Custom with your own name). Each focus fills a starter exercise list (`custom_split.dart`); a day that keeps its label keeps the exercises already planned. The page opens with the current week filled in; the sheet now scrolls on small phones.
- [x] Notification sound: Fit One's own chime (three rising bell notes, about 1 s) for water, move, rest timer, workout reminder, daily summary and weekly check-in. Made by `tool/make_notification_sound.py`; Android `res/raw/fitone_chime.wav` (kept from shrinking by `res/raw/keep.xml`) on new channels (v4 / v3 / v2, old ones deleted, since Android fixes a channel's sound when it is created); iOS `Runner/fitone_chime.wav` added to the Xcode project. The ongoing workout timer stays silent. iOS not built here (no Xcode on this machine).
- [x] Robot hello: a speech bubble grows out beside the robot button (left of it, tail pointing at it) about a second after a screen opens: a greeting first, then nudges from today (kcal left, water, steps, nothing logged yet). It stays about 5 s, tapping it opens the chat, at most once every 90 s across tabs, still with reduced motion (`CoachHello`, `CoachButton`).
- [x] Today: the "Active" ring compared active minutes with a fixed 30 and showed full at half the step goal. It is now "Walk": km walked of the km your step goal stands for, filled by steps / step goal (5,238 of 10,000 is about half); active minutes moved under it.
- [x] Tests: `test/round35_test.dart` (8): focus lists and ids, label mapping, keeping a day's exercises, building and saving a split from the sheet, hello messages, the bubble beside the robot and its quiet gap, the Walk ring, the chime files and channels.

## Round 36: Kai, countdown everywhere, diet link, workout screen, stretches, clean-up (v1.0.40+41)

- [x] Every message bar (84 in 20 files) shows the 3-2-1 countdown ring and goes after 3 s: one `fitSnackBar` builder (`undo_snack_bar.dart`); moved with `.claude/helper-scripts/snackbar_codemod.py`.
- [x] Daily log: a "Your diet" card above My diet meals: "Create your diet" when there is no plan, "Log your diet" (with meals and kcal) when there is; both open the Your diet tab.
- [x] The assistant is named **Kai** ("kai" is hand in Malayalam: a helping hand). It introduces itself in greetings, "who are you" and the chat header ("Kai, your Fit One coach").
- [x] Today: Kai talks on its own line above the greeting (robot plus bubble, nothing covered), a new line every 6 s: greeting with its name, log your meal, kcal left, protein to go, drink water, steps to go, today's workout, sleep, daily summary (evening) and tips. Tapping a line opens the chat and asks it. Pauses in the background. On screens with a title bar the bubble appears just below the robot.
- [x] Kai's new records (`coach_records.dart`): workouts by day with time, sets, kg lifted and each exercise (sets × reps @ top kg); muscles trained in 7 days and what was missed; when a muscle was last trained; days since the last workout; heart rate now, lowest and highest with times, average, resting, and during workouts; calories burned today; last meal; fibre; distance; macros split; healthy weight for your height. Food diary lists each food with time, kcal, protein, carbs, fat and fibre under each meal.
- [x] `test/kai_questions_test.dart`: 105 everyday questions (English, Manglish, typos) with the answer each must give, on a realistic week (`test/support/kai_fixture.dart`).
- [x] Workout screen: "Finish workout" at the top; "Skip warm-up" is a highlighted button; "Why warm up?" moved to the bottom; one exercise open at a time (first unfinished open with photo, target and sets; the rest show photo, name and progress; tap to open; finishing an exercise opens the next).
- [x] Move demos: warm-up and stretch moves play their start and end photos like a short clip (play/pause; still with reduced motion, where the button steps between them). 128 of 135 warm-up and stretch moves got their second photo via `tool/add_motion_frames.py` (matched by name, or by name plus a photo check); 7 kept one photo. Not a real video: that needs licensed clips.
- [x] After a workout, the stretch card opens a Stretch page (photos and hold times); each stretch has the demo, a hold timer, numbered steps and Next.
- [x] Clean-up: removed unused code (weight-step setting, deleteWeightEntry, loadActiveSession, feet/inches and fl oz converters); no unused files, packages or assets found.

## Round 37: Daily log order (v1.0.41+42)

- [x] A "Log what you eat today" header (on past days: "Log what you ate on <day>") with one line of help now sits right under the rings, introducing Recent foods and the meals, so it is clear where food is logged.
- [x] "Protein to go" moved down: second from the end, after My diet meals and before the complete-protein card.

## Round 37b: skip and close stretching (v1.0.42+43)

- [x] Stretch list: "Skip stretching" in the top bar, and Skip / Start stretching at the bottom.
- [x] Each stretch: a close (X) at top-left that leaves stretching altogether (back still returns to the list); Done on the last stretch closes too.
- [x] Workout summary: the stretch suggestion card has Skip, which hides it.

## Round 37c: skip stretching on each stretch (v1.0.43+44)

- [x] Each stretch's top bar has "Skip stretching" (leaves stretching, like the list page), beside the close X.

## Round 38: demo play, pause and close (v1.0.44+45)

- [x] Every move demo (warm-up, stretches, the open exercise in a workout) has play/pause and a close (X). Close hides demos everywhere and is remembered (`move_demos_on` setting); a slim "Demo hidden, Show demo" line brings them back.
- [x] A demo plays its two positions 3 times, then pauses by itself on the start position (saves battery); tap play to watch again.

## Round 38b: demos everywhere, preview when hidden (v1.0.45+46)

- [x] Exercise details (Exercises tab) use the same move demo, with play/pause and close, instead of the fixed two-picture row. Now every large move picture in the app is the same demo: warm-up, stretches, the open exercise in a workout and exercise details. List thumbnails stay small still pictures.
- [x] "Demo hidden" shows a small photo of the move, so it is still recognisable.
- Note: 727 gym, home and cardio moves have one photo (second photos were removed in round 30 for still images), so they show the photo with close but no play; 174 moves have two photos and play.

## Round 39: cycle tracker, Kai on periods, bedtime, date of birth (v1.0.46+47)

- [x] Women's cycle and period tracker: opt-in for women on Today, a Profile switch for anyone. Regular cycles 21 to 40 days; irregular / PCOS mode predicts from the average of the last 3 to 6 cycles with a window. Late periods never start by themselves. Spotting does not reset the cycle; Light, Medium or Heavy flow starts Day 1. Add, edit and delete past periods. Stored offline in Hive (`fitone_cycle`), included in export and delete-all.
- [x] Files: `lib/core/models/cycle_models.dart`, `lib/core/utils/cycle_calculator.dart`, `lib/core/utils/cycle_reminders.dart`, `lib/core/providers/cycle_provider.dart`, `assets/data/cycle_relief.json` (4 phases, 15 foods with + Log into Nutrition, 7 relief moves, 7 tips, see-a-doctor list, sources), `lib/features/cycle/` (setup sheet, cycle screen with animated ring and week/month calendar, log sheet, Today card, Relief hub, guided exercise video with breathing pill, countdown, scrubber and controls, pose figure).
- [x] Reminders 3 days before and on the expected day at 9 AM (channel `fitone_cycle_v1`); discreet by default ("Fit One check-in"); a tap opens the tracker.
- [x] Kai knows periods: next period, late or not, cycle day and phase, cramps relief, food and exercise on a period, ovulation estimate (with a not-contraception caveat), PMS, irregular cycles and PCOS, history, reminders, logging, when to see a doctor. Typos and Manglish ("peroid", "masamura") work; "rest period" and leg cramps don't trigger it. Buttons open the tracker or the Relief hub. Kai's bubble shows the cycle line (period in N days, expected today, day N, late) and offers tracking to women until they say Not now. (`lib/core/utils/coach_wellbeing.dart`)
- [x] Bedtime: a reminder at 11 PM every night for everyone, no setting (id 808, channel `fitone_bedtime_v1`, the line changes daily). From 11 PM to 4 AM Kai only says good night in its bubble ("Time to sleep, Anu 😴 GN!"), a wind-down line at 10 PM, the Today header says "Good night". Kai answers "what time should I sleep?" and "sleep reminder".
- [x] Setup asks the date of birth right after the name, before height and weight (date picker, year first; Next waits for it). Age is now exact from the date (birthday-aware); Edit profile uses the same picker; older profiles keep their birth year until a date is added.
- [x] Tests: `test/cycle_calculator_test.dart`, `test/cycle_ui_test.dart`, `test/kai_cycle_bedtime_dob_test.dart`; onboarding walkthrough tests pick a date of birth (`test/support/onboarding_helper.dart`).

## Round 40: cloud backup (Supabase) and the first-run tour (v1.0.47+48)

- [x] Supabase schema `supabase_schema.sql`: `profiles` (profile, settings, cycle_settings) and `user_records` (one row per record, soft delete), Row Level Security on both (each user only their own rows), private `progress-photos` bucket with per-user folder policies, a keep-newest trigger on the server, and `delete_my_account()` for in-app account deletion (Google Play rule).
- [x] Offline-first two-way sync (`lib/core/sync/`, `lib/core/services/cloud_sync_service.dart`): Hive stays the source of truth. Each local change is time-stamped at once (even offline) and pushed a few seconds later; sign-in and app start pull, merge last-write-wins per record (UTC), write the winners into Hive and reload the screens. Signing into an existing account on a phone used as a guest keeps the account's profile and merges the guest's logs (never dropped). A restore is not echoed back as edits. Progress photos go to and come back from storage. Sign-out uploads what's left, then empties the phone. Delete all data while signed in also wipes the cloud copy.
- [x] Sign-in (`lib/features/auth/`): email and password (create account with email confirmation, forgot password with a reset link and a "Set a new password" dialog), phone code and Google behind build switches, "Continue without an account". Shown before setup only on new installs with cloud keys; existing users are never stopped. Profile > Account card: sign in, "Backed up N min ago", back up now, sign out, delete account.
- [x] Keys: `~/.config/fitone/supabase.env` read by `tool/package_apk.sh` (URL and publishable key only, never committed). Without it the app stays offline-only, exactly as before (this build: off until the project exists). Deep link `com.fitone.app.fitone://login-callback` registered on Android and iOS. Browser setup prompt: `docs/supabase_setup_prompt.md`.
- [x] First-run tour (`lib/features/tour/app_tour.dart`): 11 steps with a spotlight across Today (rings, calories, water, Kai, quick add), Nutrition (food search, Your diet), Workouts (plan) and Profile (settings). Starts once after setup and the reminders sheet; Skip anytime; replay from Profile > Guide > Take the app tour.
- [x] Tests: `test/cloud_sync_test.dart` (merge and conflict rules, change detection, codec round trip, engine with a fake cloud: new account, restore, guest merge, edits and deletes, conflicts, photos, sign-out), `test/app_tour_test.dart`.
- Note: phone sign-in needs a paid SMS provider in Supabase; Google needs an OAuth client. Both are off until set up.

## Round 40b: cloud backup switched on (v1.0.48+49)

- [x] Deep-link scheme is `com.fitone.app.fitone://login-callback`: a URL scheme can't contain "_", so it can't be the package id. Changed in the app, AndroidManifest, Info.plist and the setup doc; a test keeps the scheme valid and in step on both platforms.
- [x] Supabase project live (Mumbai, free plan). Checked from outside: email sign-in with confirmation on, phone and Google off, signed-out requests refused for both tables and the delete-account function.
- [x] Found while checking: this project doesn't give API roles table access by default. `supabase_schema.sql` now grants signed-in users access explicitly (Row Level Security still limits them to their own rows) and revokes it from signed-out visitors. Needs one more run in the SQL editor.
- [x] Built with cloud backup on (keys from `~/.config/fitone/supabase.env`, outside the project).

## Round 41: smooth move demos, Kai on every page, Cycle tab, email codes (v1.0.49+50)

- [x] Move demos no longer flicker: both photos stay loaded and the end photo fades in and out over the start photo (no blank frame). Slower: each position held 2 s with a 0.6 s fade, 3 plays then it pauses. The picture fills the card's width at its own shape (portrait photos sit on a blurred copy of themselves). (`lib/features/workouts/move_guide.dart`)
- [x] Second photos are back for every move that has one: 888 of 897 moves now play (690 downloaded by `tool/add_second_frames.py`, now resized to exactly the first photo's size so the two line up). Shoulder Rolls got a matching pair (Shoulder Circles). 9 have no matching photo pair in the source and stay still: Jumping Jacks, Light Cardio Warm-Up, Standing Quad, Hamstring and Figure-4 stretches, Dancer's Stretch, Split Squats, Wind Sprints. Exercise pictures grow from 21 MB to 34 MB.
- [x] Workout log: no demo above the open exercise; "Done, 1 set" instead of "1 sets".
- [x] Warm-up header on one line: "Dynamic warm-up" with "3 of 4" under it on the left, Skip warm-up on the right.
- [x] Kai on every page: the bubble now sits left of the robot (as on Today), shows soon after a page opens and again every 40 s while it stays open, and talks about that page (Nutrition: calories, protein, water, food tips; Workouts: steps, today's plan, best lifts; Cycle: cramps, next period, period foods; Profile: weight trend, goal, BMI). Each page has its own pacing, so Nutrition is no longer silent after Workouts spoke.
- [x] Cycle tab in the bottom bar after Nutrition, only for women with cycle tracking on; turning tracking off removes it (and falls back to Today). Tab ids stay stable (`AppTab`).
- [x] "Menstrual cycle" named on the tracker page and the settings card. Reminder before the period: 1 to 7 days (default 3). Discreet notifications can use your own text (up to 40 characters, "Use default" to go back).
- [x] "When to see a doctor" scrolls itself into view when opened at the bottom of the Relief hub and the tracker.
- [x] Settings: "Switch by time of day" is on for new installs. The USDA key screen is gone (the key built into the app is used).
- [x] Sign-in: after Create account a clear "Confirm your email" popup with the email address, a code box, Send again and Later; it closes by itself if the link in the email is tapped. Signing in before confirming opens the same popup. New "Email me a code" signs in without the password (existing accounts). Needs the Supabase email templates to include the code (`docs/supabase_setup_prompt.md`, part 2).
- [x] Backup: still automatic a few seconds after every change; now also a full two-way sync the first time the app opens (or comes back) each day, so yesterday is always in the cloud, and a catch-up when coming back after 15 min. The Account card says so. Delete all data and the privacy line now say what happens to the cloud copy when signed in.
- [x] Tests: `test/round41_test.dart`, `test/round41_workout_test.dart`; `test/round35_test.dart` updated for the new bubble position.
- Note: a true background backup while the app is closed is not done: Hive can't safely be opened from a second isolate, so the morning backup runs the first time the app is opened that day.
- Note: phone sign-in is built in but stays off until an SMS provider (Twilio, MessageBird, Vonage or Textlocal) is added in Supabase; Indian numbers also need DLT registration.

## Round 41b: email sign-in uses the link for now (v1.0.50+51)

- [x] Supabase only lets the email templates carry a code with a custom SMTP sender, so the emails have just the link. New build switch `SUPABASE_EMAIL_CODES` (off by default): the "Confirm your email" popup says to open the email on this phone and tap "Confirm email address" (no code box; Send again and Close), and the button reads "Email me a sign-in link". The popup closes by itself once the link signs the person in.
- [x] Supabase side (done by Claude in Chrome): email code length 6, expiry 1 hour, confirm email on.
- [x] To bring codes back: set up custom SMTP, add `{{ .Token }}` to the "Confirm signup" and "Magic Link" templates (`docs/supabase_setup_prompt.md`, part 2), then put `SUPABASE_EMAIL_CODES=true` in `~/.config/fitone/supabase.env` and rebuild.
- [x] Tests: `test/round41_test.dart` covers both popups.

## Round 41c: cycle tracking on for women from setup; Kai's Cycle tab talks periods (v1.0.51+52)

- [x] Finishing setup as Female turns cycle tracking on, so the Cycle tab shows straight away (Male or Prefer not to say: off). It can be turned off in Settings, which removes the tab.
- [x] Tracking on but no period date yet: Today shows "When did your last period start?" (Add date opens the cycle setup; Later hides it), and Kai's bubble asks for the date until Later.
- [x] Kai on the Cycle tab only talks about periods: today's cycle line (period day, late, period in N days, cycle day and phase), a tip for the current phase (period days: iron foods and gentle moves; follicular: strength; ovulation: energy peak; luteal: cravings, bloating, lighter sessions), then period topics that change daily (cramps, next period, period foods, PMS and moods, which phase, irregular cycles and PCOS, when to see a doctor, logging). No calories, water or steps there. Every line opens a question Kai answers as a period question.
- [x] Tests: `test/round41_test.dart` (setup as Female or Male, the Today prompt, Kai's prompt), `test/kai_cycle_bedtime_dob_test.dart` (Cycle tab lines and their questions).

## Round 41d: compact goal step; profile picture backed up (v1.0.52+53)

- [x] Setup "Your goal" fits a 360 x 780 phone without scrolling: smaller goal rows (outlined, the chosen one tinted), Pace as one sideways-scrolling row of chips, a tighter Goal weight card, and the daily target on one line.
- [x] The profile picture is backed up with the account (same private per-user storage folder as progress photos): uploaded when set or changed (the old one is removed), downloaded when the phone doesn't have it (signing in again or a new phone), removed from the cloud when the picture is removed. The avatar shows the initial until the download lands, then the picture.
- [x] Tests: `test/cloud_sync_test.dart` (picture up, back after sign-in, replaced, removed), `test/round41_test.dart` (goal step fits without scrolling, pace in one row).

## Round 41e: workout bar and live workout list (v1.0.53+54)

- [x] The bar above the tabs while a workout is open is redesigned: a ring with sets done ("6/12", green when all done), the workout name with a live or paused dot, "Next: <exercise>" (or "All sets done. Tap to finish"), the running clock in the workout screen's format (53:01) with Live or Paused under it, a Resume button, and Discard moved into its menu. Rounded top, outlined, no shadow.
- [x] Every exercise in the live workout is open by default, sets showing (as before); each has a close button (˄) and a closed one opens with a tap.
- [x] A finished exercise closes and moves to the bottom of the list, finished ones in the order they were done; un-ticking a set brings it back up with the ones to do (`lib/core/utils/workout_log_order.dart`).
- [x] Tests: `test/round41_workout_test.dart` (order, clock), `test/round36_test.dart` (open by default, close and reopen, finished goes last), `test/round21_test.dart` and `test/workout_flow_test.dart` (new clock text).

## Round 42: Lose fat and Gain weight goals, simpler calculator, veg or non-veg, everyday protein (v1.0.54+55)

- [x] Five goals: Lose weight, Lose fat (keep muscle), Maintain, Gain muscle, Gain weight (`GoalType.fatLoss`, `GoalType.weightGain`, with `losing`, `gaining`, `lifting` and `short`).
  - Lose fat: 0.25 or 0.5 kg a week, never more than 20% below maintenance (Lose weight: 25%), protein 1.8 to 2.4 g/kg (target 2.1) with strength training, goal weight about 3 kg down, the Recomp "Lose fat, keep muscle" goal.
  - Gain weight: +0.25, +0.5 or +0.75 kg a week (+250, +500, +750 kcal), 30% of calories from fat, protein 1.4 to 1.8 g/kg, goal weight up to about BMI 20 when underweight (else about 5 kg up), a warning when BMI is already 25 or more. Underweight diet advice now suggests Gain weight.
  - Gain muscle stays a lean +250 or +500 with the Recomp lean bulk; plain Lose weight and Gain weight clear the Recomp goal. Recomp "Lose fat, keep muscle" now sets Lose fat.
  - Checked everywhere a goal is used: calories and the weekly check-in limits, protein, goal weight suggestions, checks and "reached", weeks to goal, Kai (pace and food comparisons), the diet wizard and Your diet card, edit profile, setup, the check-in card.
- [x] Setup goal step: goals are chips with a one-line explanation, so it still fits a 360 x 780 phone with no scrolling. Edit profile uses the same chips.
- [x] Calculator tab is simpler: the daily target at the top (updates live) with protein, carbs, fat and why, then Goal chips with an explanation, Pace and activity as one-row chips, and "Use this target" (only when something changed). Saving now goes through the same profile rules as Edit profile (goal weight points the right way, Recomp goal follows, old check-in tweak reset).
- [x] Veg or non-veg: a popup asks "What do you eat?" (Vegetarian, Eggetarian, Non-vegetarian, Vegan, or Show all foods) the first time Nutrition opens after setup (not during the tour). Saved in the profile (`foodPattern`, backed up with it); Profile > Settings > Food type changes it. Food search and the Popular row show only foods that fit, with "Showing vegetarian foods" and Change. The diet wizard starts from it.
- [x] Kai: "What should I eat?" suggests everyday protein foods anyone can get (eggs, egg whites, chicken, soya, tofu, paneer, Greek yogurt, curd, milk, whey, lean beef, fish curry, sardines, kadala, peanuts), one per kind, ranked for the goal (lean for losing, filling for Gain weight), within the calories left, following the food type and foods avoided. Non-veg and egg eaters get two lists (Non-veg or Eggs, then Veg); vegetarians and vegans one. "High protein foods" lists everyday foods first and follows the food type. (`lib/core/utils/everyday_protein.dart`)
- [x] Food search: while typing, the Recent row stays and shows the recent and frequent foods that match (Manglish-aware) (`recentMatching` in `lib/core/utils/food_search.dart`).
- [x] Weekly training volume chart: the left labels no longer pile up (a label every 1,000 kg); the axis uses round steps so about four labels show (0, 10k, 20k, 30k) (`lib/core/utils/chart_axis.dart`).
- [x] Tests: `test/round42_test.dart`; goal tests updated in `test/diet_planner_test.dart`, `test/recomp_calculator_test.dart`, `test/recomp_screen_test.dart`, `test/round18_test.dart`, `test/profile_edit_test.dart`, `test/round41_test.dart`.

## Round 42b: Cycle tab for existing women after the update (v1.0.55+56)

- [x] Women who set up the app before cycle tracking came on by default get it switched on once, the first time the updated app opens, so the Cycle tab shows for them too (and Today asks for the last period date). Only when she never tracked a period: someone who tracked and turned it off keeps it off. It runs once (`cycle_auto_on_v1`), so turning it off afterwards sticks. (`CycleNotifier.shouldAutoEnable`, `autoEnableForWomenOnce`, called at app start in the shell.)
- [x] Tests: `test/round42_test.dart` (the rule, and the updated app showing the tab once); `test/round41_test.dart` marks the step done where it tests turning tracking on by hand.

## Round 43: protein per goal fixed; whole-app logic check (v1.0.56+57)

- [x] Calculator: protein (and its line) did not change between goals. A leftover Recomp goal ("Lose fat, keep muscle") kept setting protein for every goal, and the calculator preview did not apply the goal change rules. Now the preview applies the same rules as saving (the Recomp goal follows the goal), and a Recomp goal only sets protein when it matches the goal (cut with Lose fat, lean bulk with Gain muscle, recomp with Maintain: `HealthCalculators.bodyGoalFor`). Each goal shows its own protein: Lose weight 1.8 g/kg, Lose fat 2.1, Maintain 1.2 to 1.6 by activity (0.9 sedentary), Gain muscle 1.8, Gain weight 1.6.
- [x] Older profiles saved as "Lose weight" with the Recomp "Lose fat, keep muscle" goal load as Lose fat (what was chosen).
- [x] Found by the logic sweep: someone at or under the lowest healthy weight (BMI 18.5) who picked Lose weight or Lose fat got a suggested goal weight under BMI 18.5, which the check then rejected, with no way forward. Now there is no suggestion, setup and Edit profile say "losing weight is not advised. Choose Maintain, Gain muscle or Gain weight", and Next / Save wait for another goal. Suggestions just above that weight stop at a healthy weight (rounded up, never under BMI 18.5).
- [x] Whole-app logic check (`test/round43_logic_test.dart`): every goal x pace x sex x activity x 4 body sizes (over 500 cases): calorie direction and limits (25% / 20% deficit caps, +500 / +750 surplus), macros add up to the target, protein in range with the right line; goal weights suggested, valid and reachable for every goal; every goal-to-goal switch keeps pace, goal weight, Recomp goal and check-in direction consistent, and saving twice changes nothing; every Recomp goal sets matching protein; diet plans land within 10% for every goal (non-veg and veg); under 18 always maintains.
- [x] Every screen for every goal (`test/round43_screens_test.dart`): Today, Nutrition (Daily log, Food search, Your diet, Calculator), Workouts (Plan, Exercises, History), Profile (Progress, Recomp, Settings, Guide) open with no errors; the calculator shows each goal's protein, line and calories; underweight setup blocks a losing goal.

## Round 43b: Add food stands out (v1.0.57+58)

- [x] Daily log: the "Add food / Log lunch" button at the top is now a solid orange (primary) button with a plus-circle icon and bolder text, instead of a grey tonal one, so the main action on the page is easy to see (light and dark).

## Round 44: calorie balance by day, week and month (v1.0.58+59)

- [x] Daily summary now opens with Day / Week / Month. The model (`lib/core/utils/energy_balance.dart`), chosen so nothing is counted twice:
  - Base burn = resting burn (BMR, Mifflin-St Jeor at that day's weight: the last weigh-in on or before it) x 1.2, for digesting food and desk-level daily life (the Sedentary baseline most trackers use before adding exercise).
  - Walking (from steps) and finished workouts (already net of resting burn) are added on top. Burned = base + walking + workouts.
  - Balance = eaten minus burned; below zero is a deficit, above a surplus; 7,700 kcal is shown as about 1 kg.
  - Where the deficit comes from: food (base burn minus eaten), walking and workouts; the three add up to the deficit.
  - Days with no food logged are not tracked: left out of week and month totals and averages (shown grey in the chart), so a forgotten log never looks like a 2,000 kcal deficit; the view says how many days were tracked.
  - Today counts the base burn up to now, and shows the balance by midnight if nothing more is eaten.
- [x] Day view: a Calorie balance card on top (deficit or surplus, kg equivalent, eaten vs burned bars, base / walking / workouts / burned / eaten / balance, where the deficit comes from, and the plan: the goal's daily deficit or surplus and the maintenance for the activity level). The old "Net" row (eaten minus active burn only) is replaced by it; the Calories card now says "Active burn".
- [x] Week (Monday to Sunday) and Month (calendar) views, with arrows back up to 12 weeks or months: the total and average day against the plan, a bar per day (down for deficit, up for surplus, green on plan and orange off plan, dashed plan line, tap a bar for the number), eaten vs burned, the breakdown, where the deficit came from, and the weigh-ins in the period next to what the balance predicts. "How this is worked out" explains it in plain words.
- [x] Tests: `test/round44_energy_test.dart` (day maths, other days ignored, weight per day, today so far, weeks and months, untracked days, parts add up, plan and on-track, weigh-ins, chart scale, the screen in all three views); `test/round14_test.dart` updated for the new card (and no longer depends on the time of day).

## Round 45: meal times, Guide for calorie balance, Kai opens any page (v1.0.59+60)

- [x] Meal times were decided by three different rules: the main one put 3 PM to 9 PM in Dinner (a 4:30 PM tea snack defaulted to dinner), 9 PM onwards in Snacks (a 9:30 PM dinner became a snack) and midnight to 4 AM in Breakfast; Kai and the Today bubble used another split. Now one rule everywhere (`MealSlot.forHour`): breakfast 4 AM to 11 AM, lunch 11 AM to 4 PM, snack 4 PM to 7 PM (evening tea), dinner 7 PM to midnight, late-night snack after midnight.
- [x] The time saved with a food follows the meal (`MealSlot.logTime`): another day gets the meal's usual time (breakfast 8 AM, lunch 1 PM, snack 5 PM, dinner 8 PM); today keeps "now" for the current or a later meal, and the usual time for a meal already past (breakfast added at 3 PM is saved at 8 AM), so the day's log and Kai's "what did I eat" read in order. Applies to every way of logging (food sheet, Kai, meal builder, diets, relief hub, protein card). An edited entry keeps its time unless its day or meal changes. The food sheet shows "Breakfast: 4 AM to 11 AM. Saved at 8:55 AM."
- [x] Guide: new topic "Calorie balance: deficit and surplus" (how burned and the balance are worked out, where the deficit comes from, week and month, untracked days, asking Kai); the Today and Nutrition topics mention the Day / Week / Month summary, asking Kai to open any page, and the meal time windows.
- [x] Kai opens any page (`lib/core/utils/coach_places.dart`, action `openPlace`): Today, Daily summary (Day, Week, Month), Daily log, Food search, Your diet, Calculator, Workouts (Plan, Exercises, History), Progress, Recomp, Settings, Guide, Edit profile, Learn, the app tour, Cycle and Relief hub. "Open / go to / take me to / where is ..." is answered first with the page and a button; softer "show me / how do I ..." comes after Kai's other skills and how-to answers (so "show me chest exercises" still lists exercises). How-to answers now carry a button to their page. Sub-tabs open through a page request the Nutrition, Workouts and Profile pages listen for (`pageRequestProvider`, `TabRequestListener`).
- [x] Kai answers deficit and surplus questions ("am I in a deficit?", "my surplus this month") with the Daily summary's numbers (today so far and by midnight, this week or this month, kg equivalent, average day against the plan) and buttons to the Day, Week and Month views; with nothing logged it explains and points to the page. Kai's help list mentions both.
- [x] Tests: `test/round45_test.dart`; `test/round35_test.dart` and `test/round36_test.dart` no longer fail after 11 PM (Kai says good night then).

## Round 46: white text on orange buttons (v1.0.60+61)

- [x] `AppColors.onOrange` is now white (`#FFFFFF`), so the theme's `onPrimary` and `onSecondary` and the + (FAB) button are white on orange in light and dark. Filled buttons take their text from `onPrimary` (no colour forced in the filled-button theme, which tonal buttons share, so the grey tonal buttons keep their readable text). There is no ElevatedButton theme; elevated buttons are not orange-filled.
- [x] Audit: every orange fill with text or icons (setup Next / Get started and progress, Sign in and the logo, Add food, Daily summary's selected day, today's weekday circle in Workouts, Kai's chat bubbles, the profile photo pencil) already used `onPrimary`, so all turned white. Nothing forces dark text on orange; tonal buttons with orange text and the cycle calendar (white on red) were left as they were.
- [x] Owner's decision, knowing white on `#FF6B2C` is 2.84:1 (below WCAG AA 4.5:1 for small text; the previous near-black was 7.4:1). The design-system skill records it. The accessibility test (`test/widget_test.dart`) now uses `TextContrastExceptOnOrange` (`test/support/contrast.dart`): every other text must still meet 4.5:1, and only white on the brand orange at 2.8:1 or better is let through.
- [x] Tests: `test/round46_test.dart` (white on orange in both themes, FAB, filled vs tonal text colour, the contrast exception accepts only that pairing).

## Round 47: app tour fixed and covering every section (v1.0.61+62)

- [x] Bug: started from Profile > Guide, the tour stopped after the first card (Next stayed grey). The Guide passed a tab switcher that used the Guide page's own `ref`; the tour's first step goes to Today, which closes that page, so the next switch threw and the step never finished. Now every starter passes the tab notifier itself (Guide, first run, Kai), and the tour cannot get stuck: each step ends with its buttons on even if something fails (errors are reported, the card shows without a spotlight), and scrolling to a target gives up after 1 s.
- [x] The tour now covers every section (22 steps; 21 without the Cycle tab): welcome; Today (rings, calories left, water, Daily summary with the calorie balance, Kai, quick add); Nutrition (Add food with the meal times, Food search, Your diet, Calculator); Cycle (the ring, or the setup button) for women with tracking on; Workouts (plan, routines, Start, Exercises, History); Profile (Progress, Recomp, Settings, Guide); done. New targets: `today_summary`, `nutrition_add`, `nutrition_calculator`, `nutrition_log`, `cycle_ring`, `workouts_routines`, `workouts_start`, `workouts_exercises`, `workouts_history`, `profile_progress`, `profile_recomp`, `profile_guide`.
- [x] Tests: `test/app_tour_test.dart` walks the whole tour from Profile > Guide with animations on (as on a phone), checks every target is found and Next works at every step, and the earlier tests cover the new steps; the file clears the asset cache between tests (an asset load from an earlier test never finished in the next one).

## Round 48: clean-up and optimisation (v1.0.62+63)

- [x] Every Dart file is used (none imported by nothing). Removed code nothing in the app used: the Kerala food combos list and `FoodCombo`, `logFoodCombo`, the USDA key screen leftovers (`isBuiltIn`, `masked`), `showSignIn`, `DaySummary.netCalories` (the old Net row), `isBirthday`, `IntakeCheck.anyOver`, `WorkoutAnalytics.formatDuration`, the `timeForPastDay` wrapper, the unused test hooks `healthTimerRunning` and `debugReceive`, and the `applying` getter. Tests that used them now check the same behaviour another way (oil level through `logFood`, "nothing over" through the message, meal time through `MealSlot.logTime`). Kept on purpose: test helpers that check state (`resetForTests`, `setDateKeyForTest`, `resetHello`, `loadHealthVitals`, `isMonitoringActive`).
- [x] Icons: the last two Material icons (create exercise +/-) are Lucide now; the unused `cupertino_icons` package is removed. The Material icon font stays (Flutter's own back arrows and date picker use it).
- [x] Fonts: Barlow Semi Condensed Regular and SemiBold were bundled but never used (removed, about 126 KB). Found and fixed: two texts asked for weight 800, which is not bundled; with online font fetching off they fell back to the phone's font (the setup "Fit One" title and today's date in the cycle calendar). They use the bundled Bold now.
- [x] Size: the 1,720 exercise photos are WebP now (31.5 MB to 24.4 MB, same look; `tool/convert_exercise_images.py`, which the photo tools say to run after them; `tool/add_second_frames.py` recognises WebP photos). All photos are used, none missing.
- [x] Checked clean: `flutter analyze` no issues, `dart fix` nothing to fix, no debug prints or TODOs left, every dependency used, every data file loaded.
- [x] Tests: `test/round48_test.dart` keeps it clean (bundled font weights only, photos WebP and all used, Lucide only with no icon package, every data file loaded).
