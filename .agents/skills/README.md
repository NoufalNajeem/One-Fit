# Fit One agent skills

Load the skill(s) matching the task before writing code.

| When you are... | Load |
|---|---|
| Building or restyling any screen/widget | `fit-one-design-system` (+ `flutter-motion-ui`) |
| Adding or changing any animation | `fit-one-motion-choreography` |
| Designing a feature flow, screen content, or health formulas | `fit-one-fitness-ux` |
| Creating providers, models, Hive repositories | `flutter-riverpod-architecture` |
| Steps, accelerometer, Health, permissions, notifications | `flutter-fitness-sensors` |
| Any widget (quality floor), fixing jank or slow startup | `flutter-accessibility-performance` |
| Tablet / large-screen / resizable layouts | `flutter-build-responsive-layout` |
| Overflow / unbounded constraint errors | `flutter-fix-layout-issues` |
| Writing unit tests for pure logic | `dart-add-unit-test` |
| Writing widget tests | `flutter-add-widget-test` |
| End-to-end flows on device | `flutter-add-integration-test` |
| Analyzer warnings, lints, `dart fix` | `dart-run-static-analysis` |
| Type / null-safety / runtime errors | `dart-fix-runtime-errors` |

Project-specific rules (Riverpod, not ChangeNotifier/get_it) override generic advice in the
official Flutter skills. The `flutter-*` and `dart-*` skills listed above come from
github.com/flutter/skills (BSD license, kept next to each SKILL.md).
