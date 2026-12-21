import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../utils/recomp_calculator.dart';

import '../utils/water_reminders.dart';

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

  /// Channel ids. Android freezes a channel's sound and vibration when it is
  /// first created, so a change needs a new id; old ids are deleted in
  /// [_createAndroidChannels] so they do not linger in the phone's settings.
  ///
  /// v3: plain notifications with the phone's own notification sound and
  /// vibration (the custom sounds and alarm style were dropped).
  static const String waterChannelId = 'fitone_water_v3';
  static const String idleChannelId = 'fitone_idle_v3';
  static const String summaryChannelId = 'fitone_summary_v2';
  static const List<String> _retiredChannelIds = [
    'fitone_water',
    'fitone_idle',
    'fitone_water_v2',
    'fitone_idle_v2',
    'fitone_water_alarm',
    'fitone_idle_alarm',
    'fitone_summary',
  ];

  static const AndroidNotificationDetails _waterAndroid =
      AndroidNotificationDetails(
        waterChannelId,
        'Water reminders',
        channelDescription: 'Reminders to drink water during waking hours',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
      );

  static const AndroidNotificationDetails _idleAndroid =
      AndroidNotificationDetails(
        idleChannelId,
        'Move reminders',
        channelDescription: 'A nudge to stand and move after sitting too long',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
      );

  /// Schedules at the exact time (so it arrives on the minute, even when the
  /// phone is idle), falling back to an inexact time if the phone does not
  /// allow exact alarms.
  Future<void> _schedule({
    required int id,
    required DateTime when,
    required NotificationDetails details,
    required String title,
    required String body,
    DateTimeComponents? repeat,
  }) async {
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: repeat,
      title: title,
      body: body,
    );
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      await go(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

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
      _setLocalTimeZone();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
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
      await _createAndroidChannels();
    } catch (_) {
      // Safe no-op in tests and unsupported desktop environments.
    }
  }

  /// Creates the reminder channels (default sound and vibration) and removes
  /// the old ones. Safe to repeat.
  Future<void> _createAndroidChannels() async {
    if (!Platform.isAndroid) return;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return;
      for (final id in _retiredChannelIds) {
        await android.deleteNotificationChannel(channelId: id);
      }
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          waterChannelId,
          'Water reminders',
          description: 'Reminders to drink water during waking hours',
          importance: Importance.high,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          idleChannelId,
          'Move reminders',
          description: 'A nudge to stand and move after sitting too long',
          importance: Importance.high,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          summaryChannelId,
          'Daily summary',
          description: 'A recap of the day at 10 PM',
          importance: Importance.defaultImportance,
        ),
      );
    } catch (_) {}
  }

  /// Uses the phone's own time zone for scheduling. The timezone package
  /// starts in UTC, which made daily and weekly reminders fire at the wrong
  /// hour; pick the zone that matches the phone's current offset.
  static void _setLocalTimeZone() {
    try {
      final offset = DateTime.now().timeZoneOffset;
      final name = DateTime.now().timeZoneName;
      tz.Location? match;
      // Common names first (IST, GST and so on), then any zone with the offset.
      const preferred = {
        330: 'Asia/Kolkata',
        240: 'Asia/Dubai',
        180: 'Asia/Riyadh',
        480: 'Asia/Singapore',
        0: 'Europe/London',
      };
      final pick = preferred[offset.inMinutes];
      if (pick != null) match = tz.getLocation(pick);
      match ??= tz.timeZoneDatabase.locations.values.firstWhere(
        (l) =>
            l.currentTimeZone.offset == offset &&
            l.currentTimeZone.abbreviation == name,
        orElse: () => tz.timeZoneDatabase.locations.values.firstWhere(
          (l) => l.currentTimeZone.offset == offset,
          orElse: () => tz.UTC,
        ),
      );
      tz.setLocalLocation(match);
    } catch (_) {}
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Notifications allowed (always false off a phone).
  Future<bool> notificationsAllowed() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
    await init();
    try {
      if (Platform.isAndroid) {
        return await _android?.areNotificationsEnabled() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final p = await ios?.checkPermissions();
      return p?.isEnabled ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Exact-time reminders allowed (Android 12+ asks for this separately).
  Future<bool> exactTimeAllowed() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    await init();
    try {
      return await _android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the system "Alarms and reminders" page for Fit One.
  Future<void> requestExactTime() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await init();
    try {
      await _android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
    await init();
    if (!_initialized) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final ok = await android?.requestNotificationsPermission() ?? false;
        // Exact timing: Android 12 asks the person once in system settings;
        // on 13+ it is granted with the app (USE_EXACT_ALARM).
        try {
          final canExact =
              await android?.canScheduleExactNotifications() ?? true;
          if (!canExact) await android?.requestExactAlarmsPermission();
        } catch (_) {}
        return ok;
      }
      if (Platform.isIOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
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
      for (var i = 0; i < WaterReminders.maxSlots; i++) {
        await _plugin.cancel(id: waterReminderBaseId + i);
      }

      if (!enabled) return;

      final now = DateTime.now();
      final remainingMl = goalMl - consumedMl;
      const details = NotificationDetails(
        android: _waterAndroid,
        iOS: DarwinNotificationDetails(),
      );

      // Today's goal met: no more reminders today, but tomorrow's still go out.
      final times = WaterReminders.slots(
        now: now,
        intervalMinutes: intervalMinutes,
        startHour: wakingStartHour,
        endHour: wakingEndHour,
        includeToday: consumedMl < goalMl,
      );
      for (var i = 0; i < times.length; i++) {
        final t = times[i];
        final isToday =
            t.year == now.year && t.month == now.month && t.day == now.day;
        await _schedule(
          id: waterReminderBaseId + i,
          when: t,
          details: details,
          title: 'Hydration check',
          body: isToday
              ? '$remainingMl ml to go. A glass now keeps you on track.'
              : 'A glass of water now. Goal today: $goalMl ml.',
        );
      }
    } catch (_) {}
  }

  Future<void> showIdleAlert(int minutesStill) async {
    await init();
    if (!_initialized) return;
    try {
      const details = NotificationDetails(
        android: _idleAndroid,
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
        android: _idleAndroid,
        iOS: DarwinNotificationDetails(),
      );
      await _schedule(
        id: idleAlertId,
        when: target,
        details: details,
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
      final target = tz.TZDateTime.now(tz.local)
          .add(Duration(seconds: seconds));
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

  /// The daily summary at [summaryHour] (10 PM), repeating every day.
  Future<void> scheduleDailySummary({
    required String nextWorkoutTitle,
    required bool enabled,
    int summaryHour = 22,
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
          summaryChannelId,
          'Daily summary',
          channelDescription: 'A recap of the day at 10 PM',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );
      await _schedule(
        id: dailySummaryId,
        when: scheduled,
        details: details,
        repeat: DateTimeComponents.time,
        title: 'Your daily summary',
        body:
            'See how today went: steps, water, food and workout. Next: $nextWorkoutTitle.',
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
      await _schedule(
        id: weeklyCheckInId,
        when: next,
        details: details,
        repeat: DateTimeComponents.dayOfWeekAndTime,
        title: 'Weekly check-in',
        body: 'Log your weight and waist to see how your progress is going.',
      );
    } catch (_) {}
  }
}
