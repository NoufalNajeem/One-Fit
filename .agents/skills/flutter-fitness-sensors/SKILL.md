---
name: flutter-fitness-sensors
description: >-
  Configures and implements Android-first and iOS-equal pedometer step tracking,
  accelerometer sedentary/idle detection, Apple Health / Google Health Connect sync,
  and local scheduled/instant notifications. Use when working on sensors, health data,
  permissions, or reminder notifications.
---

# Fit One — Fitness Sensors, Health Sync & Notifications

## Platform Permissions
### Android (`android/app/src/main/AndroidManifest.xml`)
- `ACTIVITY_RECOGNITION` (runtime permission on Android 10+ for step counter)
- `POST_NOTIFICATIONS` (runtime permission on Android 13+)
- `SCHEDULE_EXACT_ALARM` / `RECEIVE_BOOT_COMPLETED` / `VIBRATE`
- Health Connect permissions (`android.permission.health.READ_STEPS`, `WRITE_STEPS`, `READ_ACTIVE_CALORIES_BURNED`, `READ_WEIGHT`) + `ACTION_SHOW_PERMISSIONS_RATIONALE` intent filter.

### iOS (`ios/Runner/Info.plist`)
- `NSMotionUsageDescription`
- `NSHealthShareUsageDescription`
- `NSHealthUpdateUsageDescription`
- `UIBackgroundModes` (`fetch`, `processing` if background health sync is enabled)

## Implementation Rules
1. **Graceful Degradation**: Hardware sensors (`Pedometer.stepCountStream`, `accelerometerEventStream`) and Health APIs can throw `MissingPluginException` or `PlatformException` on emulators or tests. Wrap all platform calls in `try/catch` and fall back to manual/simulated counters when unavailable.
2. **Idle Detection & Background Limits**: Compute rolling acceleration magnitude `sqrt(x^2 + y^2 + z^2)` delta from gravity (~9.81 m/s²) while the app is in the foreground. Because Android/iOS suspend accelerometer streams on backgrounding to preserve battery, Fit One pauses streams on `AppLifecycleState.paused`, schedules a waking-hours "time to move" local notification at `now + idleAlertMinutes`, and cancels it on resume when steps increased (or via Health sync).
3. **Onboarding Rationale**: Present clear, friendly permission explanation cards before triggering OS permission prompts.
