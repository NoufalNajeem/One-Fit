---
name: flutter-riverpod-architecture
description: >-
  Guides feature scaffolding, Riverpod state management, Hive local persistence,
  and verification workflows for the Fit One Flutter app. Use whenever adding
  or modifying features, providers, models, or storage repositories.
---

# Fit One — Flutter & Riverpod Architecture

## Directory Layout
- `lib/core/theme/` — Material 3 light/dark `ThemeData`, energetic orange palette, typography, spacing tokens.
- `lib/core/storage/` — Hive initialization and typed repository adapters.
- `lib/core/services/` — Sensor, health sync, notification, and permission services.
- `lib/core/utils/` — Pure calculation engines (BMR/TDEE, macro split, water target, formatting).
- `lib/features/<feature>/` — Feature-first modules (`onboarding`, `dashboard`, `nutrition`, `workouts`, `progress`, `profile`).

## State & Persistence Workflow
1. Define immutable Dart model classes with `copyWith`, `toMap`, and `fromMap` so Hive boxes store clean JSON-compatible maps without codegen fragility.
2. Expose repositories via Riverpod `Provider`, and reactive UI state via `NotifierProvider`.
3. Persist every user mutation (logged food, water intake, step snapshot, workout routine, weight check-in, profile update) immediately to its Hive box.

## Verification Checklist
1. Run `flutter pub get` after any `pubspec.yaml` update.
2. Run `flutter analyze` — fix all errors, warnings, and lints.
3. Run `flutter test` — ensure all unit and widget tests pass.
