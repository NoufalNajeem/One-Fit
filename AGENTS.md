# Fit One — Project Rules & Architecture

## Overview
- **App Name**: Fit One
- **Framework**: Flutter (Dart) with Material 3
- **Platforms**: Android-first with equal iOS support (`android/` and `ios/` permissions, configs, and responsive layouts)
- **Visual Identity**: Energetic Orange (`#FF6B2C`) primary accent against neutral dark (`#0D0F14` / `#161A22`) and crisp off-white (`#F8F9FB`) surfaces, dark & light theme support, `lucide_icons_flutter` iconography throughout.

## Architecture & Tech Stack
- **State Management**: `flutter_riverpod` (`Notifier` / `AsyncNotifier` providers)
- **Local Storage**: `hive_flutter` (offline-first persistence for user profile, food logs, water logs, step/idle history, custom workout routines, and weight trend entries)
- **Sensors & Health**: `pedometer`, `sensors_plus`, `health`, `permission_handler`, `flutter_local_notifications`, `timezone`
- **Charts & Motion**: `fl_chart`, `flutter_animate`, `flutter_staggered_animations`, `confetti`, custom `CustomPainter` rings & water fill animations

## Coding & Verification Standards
1. Keep domain logic (BMR/TDEE calculators, macro splits, idle motion detector, water goal formula) pure and covered by unit tests in `test/`.
2. Guard all platform sensor/health/notification calls gracefully so widget tests, emulators without step sensors, and desktop/CI environments never crash.
3. Never hardcode colors outside `AppTheme` / `ColorScheme` extensions.
4. Before concluding any task, run `flutter analyze` and `flutter test` and ensure zero errors and 100% passing tests.

## Skills
Before starting a task, open `.agents/skills/README.md` and load the matching skills. UI work must follow `fit-one-design-system` and `fit-one-motion-choreography`, and pass the visual QA checklist at the end of the design system skill.

## Open review
`REVIEW.md` lists bugs found in code review. Fix those items (tick them off in the file) before building new features.
