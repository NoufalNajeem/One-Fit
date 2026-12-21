/// One person can carry a phone and wear a watch at the same time, so both
/// count the same walk; adding their totals would double the steps.
///
/// Health Connect only gets watch steps when the watch app syncs, while the
/// phone's sensor counts live (but only from when Fit One first reads it each
/// day). So the main count is:
///
///   watch steps at the last Health check + phone steps since that check
///
/// which moves live as you walk and is corrected at every check (every 5
/// minutes while the app is open). Without Health data, it is the phone's
/// own count. The phone's own total wins if it is ever higher.
abstract final class StepSources {
  /// Main steps and their source label.
  ///
  /// [phone] is this phone's sensor today, [manual] steps added by hand,
  /// [health] the best single app in Health Connect / Apple Health,
  /// [healthSource] its name and [phoneAtHealthSync] the phone count at the
  /// moment [health] was read.
  static (int steps, String source) combine({
    required int phone,
    required int manual,
    bool phoneLive = true,
    int? health,
    String? healthSource,
    int? phoneAtHealthSync,
  }) {
    final own = phone + manual;
    if (health == null) return (own, 'Phone');
    final sinceSync = phone - (phoneAtHealthSync ?? phone);
    final blended = health + (sinceSync > 0 ? sinceSync : 0) + manual;
    if (blended >= own) {
      final name = healthSource ?? 'Watch';
      return (blended, phoneLive && sinceSync > 0 ? '$name + phone' : name);
    }
    return (own, 'Phone');
  }

  /// The best single app from per-app step totals, so two apps that both
  /// wrote the same walk (a watch app and a phone app) are not added up.
  /// Fit One's own records are ignored.
  static (int, String)? bestSource(Map<String, int> totalsBySource) {
    (int, String)? best;
    totalsBySource.forEach((source, total) {
      if (source.toLowerCase().contains('fitone') || total <= 0) return;
      if (best == null || total > best!.$1) best = (total, source);
    });
    return best;
  }
}
