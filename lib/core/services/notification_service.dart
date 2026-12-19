import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../utils/recomp_calculator.dart';

import '../utils/health_calculators.dart';

/// Handles local notifications for water intervals, idle move reminders,
/// workout rest timer, and evening daily summary.
///
/// Initialization is memoized so any early call safely awaits [init] without races.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initFuture;

  static const int waterReminderBaseId = 100;
  static const int idleAlertId = 202;
  static const int dailySummaryId = 303;
  static const int restTimerId = 404;
  static const int weeklyCheckInId = 505;

  Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _doInit();
  }

  Future<void> _doInit() async {
    if (kIsWeb) return;
    if (!(Platform.isAndroid || Platform.isIOS)) return;

    try {
      tz_data.initializeTimeZones();
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      // Safe no-op in tests and unsupported desktop environments.
    }
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
    await init();
    if (!_initialized) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? false;
      }
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (_) {}
    return false;
  }

  /// Schedules repeating hydration reminders at [intervalMinutes] strictly within
  /// [wakingStartHour]–[wakingEndHour] and cancels all pending slots once [consumedMl] >= [goalMl].
  Future<void> syncWaterReminders({
    required int intervalMinutes,
    required int consumedMl,
    required int goalMl,
    required int wakingStartHour,
    required int wakingEndHour,
    required bool enabled,
  }) async {
    await init();
    if (!_initialized) return;
    try {
      for (var i = 0; i < 12; i++) {
        await _plugin.cancel(id: waterReminderBaseId + i);
      }

      if (!enabled || consumedMl >= goalMl) return;

      final now = DateTime.now();
      final remainingMl = goalMl - consumedMl;
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_water',
          'Hydration reminders',
          channelDescription: 'Reminders to drink water during waking hours',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );

      var slotIndex = 0;
      var candidate = now.add(Duration(minutes: intervalMinutes));
      final endOfToday =
          DateTime(now.year, now.month, now.day, wakingEndHour, 0);

      while (candidate.isBefore(endOfToday) && slotIndex < 12) {
        if (HealthCalculators.shouldScheduleWaterReminder(
          now: candidate,
          consumedMl: consumedMl,
          goalMl: goalMl,
          wakingStartHour: wakingStartHour,
          wakingEndHour: wakingEndHour,
          remindersEnabled: enabled,
        )) {
          await _plugin.zonedSchedule(
            id: waterReminderBaseId + slotIndex,
            scheduledDate: tz.TZDateTime.from(candidate, tz.local),
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: 'Hydration check',
            body: '$remainingMl ml to go. A glass now keeps you on track.',
          );
          slotIndex++;
        }
        candidate = candidate.add(Duration(minutes: intervalMinutes));
      }
    } catch (_) {}
  }

  Future<void> showIdleAlert(int minutesStill) async {
    await init();
    if (!_initialized) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_idle',
          'Move reminders',
          channelDescription: 'Alerts when prolonged sitting is detected',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.show(
        id: idleAlertId,
        title: 'Time to stand and move',
        body:
            'You have been still for $minutesStill min. A 2-minute walk helps reset focus.',
        notificationDetails: details,
      );
    } catch (_) {}
  }

  /// Schedules a one-shot move reminder when the app backgrounds, only if the
  /// target time falls within waking hours. Cancelled on resume if steps increased.
  Future<void> scheduleIdleReminderForBackground({
    required int delayMinutes,
    required int wakingStartHour,
    required int wakingEndHour,
    required bool enabled,
  }) async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: idleAlertId);
      if (!enabled) return;

      final target = DateTime.now().add(Duration(minutes: delayMinutes));
      if (target.hour < wakingStartHour || target.hour >= wakingEndHour) {
        return;
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_idle',
          'Move reminders',
          channelDescription: 'Alerts when prolonged sitting is detected',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.zonedSchedule(
        id: idleAlertId,
        scheduledDate: tz.TZDateTime.from(target, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Time to stand and move',
        body:
            'If you have been sitting for $delayMinutes min, take a short walk.',
      );
    } catch (_) {}
  }

  Future<void> cancelIdleReminder() async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: idleAlertId);
    } catch (_) {}
  }

  Future<void> scheduleRestTimerDone(int seconds) async {
    await init();
    if (!_initialized || seconds <= 0) return;
    try {
      await _plugin.cancel(id: restTimerId);
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_rest',
          'Workout rest timer',
          channelDescription: 'Notifies when rest countdown reaches zero',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );
      final target = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
      await _plugin.zonedSchedule(
        id: restTimerId,
        scheduledDate: target,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Rest complete',
        body: 'Ready for your next set.',
      );
    } catch (_) {}
  }

  Future<void> cancelRestTimer() async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: restTimerId);
    } catch (_) {}
  }

  /// Schedules the optional evening summary notification for [summaryHour] today
  /// (or tomorrow if that hour has already passed).
  Future<void> scheduleDailySummary({
    required String nextWorkoutTitle,
    required int summaryHour,
    required bool enabled,
  }) async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: dailySummaryId);
      if (!enabled) return;

      final now = DateTime.now();
      var scheduled = DateTime(now.year, now.month, now.day, summaryHour, 0);
      if (!scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_summary',
          'Daily summary',
          channelDescription: 'Evening recap of steps, water, and workout',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.zonedSchedule(
        id: dailySummaryId,
        scheduledDate: tz.TZDateTime.from(scheduled, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Fit One daily summary',
        body: 'See how today went with steps, water and food. Next: $nextWorkoutTitle.',
      );
    } catch (_) {}
  }

  /// Weekly "log your weight and waist" prompt, repeating on [weekday] at [hour].
  Future<void> syncWeeklyCheckInReminder({
    required bool enabled,
    int weekday = DateTime.sunday,
    int hour = 9,
  }) async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: weeklyCheckInId);
      if (!enabled) return;

      final next = RecompCalculator.nextWeeklyOccurrence(
        DateTime.now(),
        weekday: weekday,
        hour: hour,
      );
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'fitone_checkin',
          'Weekly check-in',
          channelDescription: 'Weekly prompt to log weight and waist',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _plugin.zonedSchedule(
        id: weeklyCheckInId,
        scheduledDate: tz.TZDateTime.from(next, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        title: 'Weekly check-in',
        body: 'Log your weight and waist to see how your progress is going.',
      );
    } catch (_) {}
  }
}
