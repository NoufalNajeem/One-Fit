import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/cloud_backend.dart';
import '../services/cloud_config.dart';
import '../services/cloud_sync_service.dart';
import 'fit_providers.dart';

enum CloudStatus { off, idle, syncing, error }

class CloudState {
  const CloudState({
    this.status = CloudStatus.off,
    this.userId,
    this.account,
    this.lastSync,
    this.error,
    this.choice,
    this.passwordRecovery = false,
  });

  final CloudStatus status;

  /// A password reset link opened the app: ask for a new password.
  final bool passwordRecovery;
  final String? userId;

  /// Email or phone shown in Profile.
  final String? account;
  final DateTime? lastSync;
  final String? error;

  /// 'guest' or 'account' once chosen on the sign-in screen.
  final String? choice;

  bool get signedIn => userId != null;

  CloudState copyWith({
    CloudStatus? status,
    String? userId,
    String? account,
    DateTime? lastSync,
    String? error,
    String? choice,
    bool clearUser = false,
    bool clearError = false,
    bool? passwordRecovery,
  }) => CloudState(
    passwordRecovery: passwordRecovery ?? this.passwordRecovery,
    status: status ?? this.status,
    userId: clearUser ? null : (userId ?? this.userId),
    account: clearUser ? null : (account ?? this.account),
    lastSync: lastSync ?? this.lastSync,
    error: clearError ? null : (error ?? this.error),
    choice: choice ?? this.choice,
  );
}

/// Whether this build has cloud backup (overridable in tests).
final cloudEnabledProvider = Provider<bool>((ref) => CloudConfig.isConfigured);

/// Null when the app was built without Supabase keys (tests, debug).
final authServiceProvider = Provider<AuthService?>((ref) {
  if (!CloudConfig.isConfigured) return null;
  return AuthService(Supabase.instance.client.auth);
});

final cloudSyncServiceProvider = Provider<CloudSyncService?>((ref) {
  if (!CloudConfig.isConfigured) return null;
  return CloudSyncService(
    backend: SupabaseBackend(Supabase.instance.client),
    photos: StorePhotoFiles(ref.read(photoStoreProvider)),
    avatar: StorePhotoFiles(ref.read(avatarStoreProvider)),
  );
});

/// Sign-in state and sync for the whole app.
class CloudController extends Notifier<CloudState> {
  StreamSubscription<AuthState>? _sub;
  AppLifecycleListener? _lifecycle;

  AuthService? get _auth => ref.read(authServiceProvider);
  CloudSyncService? get _sync => ref.read(cloudSyncServiceProvider);

  @override
  CloudState build() {
    final sync = _sync;
    ref.onDispose(() {
      _sub?.cancel();
      _lifecycle?.dispose();
      sync?.stopWatching();
    });
    final auth = _auth;
    if (auth == null) return const CloudState();
    try {
      // Coming back to the app: the morning backup and a catch-up.
      _lifecycle = AppLifecycleListener(onResume: () => unawaited(catchUp()));
    } catch (_) {
      // No Flutter binding (pure unit tests).
    }
    final user = auth.user;
    _sub = auth.changes.listen(_onAuth, onError: (_) {});
    final initial = CloudState(
      status: CloudStatus.idle,
      userId: user?.id,
      account: user == null ? null : _label(user),
      lastSync: CloudSyncService.lastSync,
      choice: CloudSyncService.authChoice,
    );
    if (user != null) {
      // Signed in from an earlier run: catch up, then keep pushing.
      Future.microtask(() => _startSync(firstLogin: false));
    }
    return initial;
  }

  static String _label(User u) =>
      (u.email?.isNotEmpty ?? false) ? u.email! : (u.phone ?? 'Signed in');

  void _onAuth(AuthState s) {
    final user = s.session?.user;
    if (s.event == AuthChangeEvent.passwordRecovery) {
      state = state.copyWith(passwordRecovery: true);
    }
    if (s.event == AuthChangeEvent.signedIn && user != null) {
      if (state.userId == user.id) return;
      state = state.copyWith(
        userId: user.id,
        account: _label(user),
        status: CloudStatus.syncing,
      );
      unawaited(_startSync(firstLogin: true));
    } else if (s.event == AuthChangeEvent.signedOut) {
      state = state.copyWith(clearUser: true);
    }
  }

  Future<void> _startSync({required bool firstLogin}) async {
    final sync = _sync;
    final uid = state.userId;
    if (sync == null || uid == null) return;
    if (firstLogin) {
      await CloudSyncService.setAuthChoice('account');
      state = state.copyWith(choice: 'account');
    }
    await syncNow(firstLogin: firstLogin);
    sync.watch(
      uid,
      onSynced: (_) => state = state.copyWith(
        status: CloudStatus.idle,
        lastSync: CloudSyncService.lastSync,
        clearError: true,
      ),
      onError: (e) => state = state.copyWith(
        status: CloudStatus.error,
        error: AuthService.friendly(e),
      ),
    );
  }

  /// Backs up by itself: every change is sent a few seconds after it is
  /// made, and the first time the app is opened (or comes back) each day a
  /// full two-way sync makes sure the whole of yesterday is in the cloud.
  /// Coming back more than 15 minutes after the last sync also checks for
  /// changes from other phones. Offline, it waits for the next time.
  Future<bool> catchUp() async {
    if (state.userId == null || state.status == CloudStatus.syncing) {
      return false;
    }
    final now = DateTime.now();
    final due =
        CloudSyncService.dailyDue(CloudSyncService.lastDailyBackup, now) ||
        CloudSyncService.stale(CloudSyncService.lastSync, now);
    if (!due) return false;
    return syncNow();
  }

  /// Pull and merge now. Returns false when offline or failing.
  Future<bool> syncNow({bool firstLogin = false}) async {
    final sync = _sync;
    final uid = state.userId;
    if (sync == null || uid == null) return false;
    state = state.copyWith(status: CloudStatus.syncing, clearError: true);
    try {
      final r = await sync.pull(uid, firstLogin: firstLogin);
      if (r.changedLocal) {
        await ref.read(userProfileProvider.notifier).reloadFromStorage();
      }
      state = state.copyWith(
        status: CloudStatus.idle,
        lastSync: CloudSyncService.lastSync,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        status: CloudStatus.error,
        error: AuthService.friendly(e),
      );
      return false;
    }
  }

  Future<AuthResult> setNewPassword(String password) async {
    final r =
        await _auth?.updatePassword(password) ??
        const AuthResult.fail('Not available');
    if (r.ok) state = state.copyWith(passwordRecovery: false);
    return r;
  }

  Future<void> continueAsGuest() async {
    await CloudSyncService.setAuthChoice('guest');
    state = state.copyWith(choice: 'guest');
  }

  /// Uploads what is left (if online), then empties this phone.
  Future<void> signOut() async {
    final sync = _sync;
    final uid = state.userId;
    if (sync != null && uid != null) {
      try {
        await sync.push(uid).timeout(const Duration(seconds: 15));
      } catch (_) {}
      await sync.clearLocal();
    }
    await _auth?.signOut();
    await ref.read(userProfileProvider.notifier).reloadFromStorage();
    state = const CloudState(status: CloudStatus.idle);
  }

  /// Wipes the cloud copy (Profile > Delete all data while signed in).
  Future<void> deleteCloudData() async {
    final sync = _sync;
    final uid = state.userId;
    if (sync == null || uid == null) return;
    sync.stopWatching();
    await sync.backend.deleteAllData(uid);
    await sync.forgetSynced();
  }

  /// Deletes the account and its data, then signs out and empties the phone.
  Future<void> deleteAccount() async {
    final sync = _sync;
    final uid = state.userId;
    if (sync == null || uid == null) return;
    sync.stopWatching();
    await sync.backend.deleteAccount(uid);
    await sync.clearLocal();
    await _auth?.signOut();
    await ref.read(userProfileProvider.notifier).reloadFromStorage();
    state = const CloudState(status: CloudStatus.idle);
  }

  /// After delete-all while signed in: start pushing the new data again.
  void resumeWatching() {
    final sync = _sync;
    final uid = state.userId;
    if (sync == null || uid == null) return;
    sync.watch(uid);
  }
}

final cloudProvider = NotifierProvider<CloudController, CloudState>(
  CloudController.new,
);
