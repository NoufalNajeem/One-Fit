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
