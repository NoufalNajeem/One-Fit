import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cycle_models.dart';
import '../models/fitness_models.dart';
import '../services/notification_service.dart';
import '../storage/fit_storage.dart';
import '../utils/cycle_calculator.dart';
import '../utils/cycle_reminders.dart';
import 'fit_providers.dart';

/// Cycle tracking data: settings, periods and daily logs.
class CycleState {
  const CycleState({
    this.settings = const CycleSettings(),
    this.periods = const [],
    this.logs = const {},
  });

  final CycleSettings settings;
  final List<CyclePeriodRange> periods;
  final Map<String, CycleDailyLog> logs;

  bool get hasData => periods.isNotEmpty;

  CycleState copyWith({
    CycleSettings? settings,
    List<CyclePeriodRange>? periods,
    Map<String, CycleDailyLog>? logs,
  }) => CycleState(
    settings: settings ?? this.settings,
    periods: periods ?? this.periods,
    logs: logs ?? this.logs,
  );
}

class CycleNotifier extends Notifier<CycleState> {
  @override
  CycleState build() {
    try {
      return CycleState(
        settings: FitStorage.loadCycleSettings(),
        periods: FitStorage.loadCyclePeriods(),
        logs: FitStorage.loadCycleLogs(),
      );
    } catch (_) {
      return const CycleState();
    }
  }

  Future<void> _save(CycleState next) async {
    state = next;
    try {
      await FitStorage.saveCycleSettings(next.settings);
      await FitStorage.saveCyclePeriods(next.periods);
      await FitStorage.saveCycleLogs(next.logs);
    } catch (_) {}
    await reschedule();
  }

  /// Schedules (or cancels) the cycle reminders for the current state.
  Future<void> reschedule() async {
    final now = clock.now();
    final status = CycleCalculator.status(
      settings: state.settings,
      periods: state.periods,
      today: now,
    );
    await NotificationService.instance.syncCycleReminders(
      CycleReminders.plan(settings: state.settings, status: status, now: now),
    );
  }

  /// The setup sheet: turns tracking on and records the last period start.
  Future<void> completeSetup({
    required DateTime lastStart,
    required int cycleLength,
    required int periodLength,
    required bool irregular,
    required bool notifyBefore,
    required bool notifyExpected,
    required bool discreet,
  }) async {
    final start = CycleCalculator.dateOnly(lastStart);
    final periods = [...state.periods];
    final known = periods.any(
      (p) => CycleCalculator.days(p.start, start).abs() <= 2,
    );
    if (!known) periods.add(CyclePeriodRange(start: start));
    periods.sort((a, b) => a.start.compareTo(b.start));
    await _save(
      state.copyWith(
        settings: state.settings.copyWith(
          enabled: true,
          cycleLength: cycleLength,
          periodLength: periodLength,
          irregular: irregular,
          notifyBefore: notifyBefore,
          notifyExpected: notifyExpected,
          discreet: discreet,
        ),
        periods: periods,
      ),
    );
  }

  Future<void> updateSettings(CycleSettings s) =>
      _save(state.copyWith(settings: s));

  Future<void> setEnabled(bool on) =>
      _save(state.copyWith(settings: state.settings.copyWith(enabled: on)));

  /// Whether to switch tracking on for someone who set up the app before
  /// it came on for women by default: a woman, set up, tracking off, and
  /// never tracked a period (someone who tracked and then turned it off
  /// keeps it off). Only once. Pure, so tested.
  static bool shouldAutoEnable({
    required UserProfile profile,
    required CycleState state,
    required bool alreadyDone,
  }) =>
      !alreadyDone &&
      profile.onboardingComplete &&
      profile.sex == BiologicalSex.female &&
      !state.settings.enabled &&
      !state.hasData;

  /// Runs [shouldAutoEnable] once after an update, so existing women users
  /// get the Cycle tab like new ones.
  Future<void> autoEnableForWomenOnce(UserProfile profile) async {
    bool done;
    try {
      done = FitStorage.loadCycleAutoOnDone();
    } catch (_) {
      return;
    }
    if (done || !profile.onboardingComplete) return;
    if (shouldAutoEnable(profile: profile, state: state, alreadyDone: done)) {
      await setEnabled(true);
    }
    try {
      await FitStorage.saveCycleAutoOnDone();
    } catch (_) {}
  }

  /// "Not now" on the gentle setup prompt.
  Future<void> dismissPrompt() => _save(
    state.copyWith(settings: state.settings.copyWith(promptDismissed: true)),
  );

  /// "Not yet" on "Has your period started?": hide it for today.
  Future<void> notYet(DateTime today) => _save(
    state.copyWith(
      settings: state.settings.copyWith(notYetDate: FitStorage.dateKey(today)),
    ),
  );

  /// Saves a day's log. Light, medium or heavy flow on a new day starts a
  /// period (Day 1); spotting never does.
  Future<void> logDay(CycleDailyLog log) async {
    final logs = {...state.logs};
    if (log.isEmpty) {
      logs.remove(log.dateKey);
    } else {
      logs[log.dateKey] = log;
    }
    final periods = CycleCalculator.applyFlow(
      state.periods,
      DateTime.parse(log.dateKey),
      log.flow,
      state.settings.periodLength,
    );
    await _save(state.copyWith(logs: logs, periods: periods));
  }

  /// "Yes, it started" for [date]: a period day with medium flow, unless
  /// the day already has a flow logged.
  Future<void> startPeriod(DateTime date) {
    final key = FitStorage.dateKey(date);
    final old = state.logs[key];
    return logDay(
      CycleDailyLog(
        dateKey: key,
        flow: old != null && old.flow.isPeriod ? old.flow : FlowLevel.medium,
        symptoms: old?.symptoms ?? const {},
        mood: old?.mood,
        energy: old?.energy,
        note: old?.note ?? '',
      ),
    );
  }

  /// Marks [date] as the last day of the period it belongs to.
  Future<void> endPeriod(DateTime date) async {
    final d = CycleCalculator.dateOnly(date);
    final sorted = [...state.periods]
      ..sort((a, b) => a.start.compareTo(b.start));
    for (var i = sorted.length - 1; i >= 0; i--) {
      if (!sorted[i].start.isAfter(d)) {
        sorted[i] = sorted[i].copyWith(end: d);
        break;
      }
    }
    await _save(state.copyWith(periods: sorted));
  }

  /// Adds a past period (from the history list), keeping order.
  Future<void> addPeriod(DateTime start, DateTime end) async {
    final s = CycleCalculator.dateOnly(start);
    final e = CycleCalculator.dateOnly(end);
    final periods =
        state.periods
            .where((p) => CycleCalculator.days(p.start, s).abs() > 2)
            .toList()
          ..add(CyclePeriodRange(start: s, end: e.isBefore(s) ? s : e))
          ..sort((a, b) => a.start.compareTo(b.start));
    await _save(state.copyWith(periods: periods));
  }

  Future<void> updatePeriod(
    CyclePeriodRange old,
    CyclePeriodRange updated,
  ) async {
    final periods = [for (final p in state.periods) p == old ? updated : p]
      ..sort((a, b) => a.start.compareTo(b.start));
    await _save(state.copyWith(periods: periods));
  }

  Future<void> deletePeriod(CyclePeriodRange p) =>
      _save(state.copyWith(periods: [...state.periods]..remove(p)));
}

final cycleProvider = NotifierProvider<CycleNotifier, CycleState>(
  CycleNotifier.new,
);

/// Today's cycle status (refreshes when the day changes), or null before
/// setup.
final cycleStatusProvider = Provider<CycleStatus?>((ref) {
  ref.watch(currentDateKeyProvider);
  final s = ref.watch(cycleProvider);
  return CycleCalculator.status(
    settings: s.settings,
    periods: s.periods,
    today: clock.now(),
  );
});

/// Phase guides, relief foods, moves and tips (assets/data/cycle_relief.json).
final cycleReliefProvider = FutureProvider<CycleRelief>((ref) async {
  final raw = await rootBundle.loadString('assets/data/cycle_relief.json');
  return CycleRelief.fromMap(jsonDecode(raw) as Map);
});
