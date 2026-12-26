import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_config.dart';

/// Result of a sign-in step, with a message the screen can show.
class AuthResult {
  const AuthResult.ok({this.needsConfirmation = false}) : error = null;
  const AuthResult.fail(this.error) : needsConfirmation = false;

  /// Signing in before the email address was confirmed.
  const AuthResult.unconfirmed()
    : error = 'Confirm your email first. Use the link or code we sent you.',
      needsConfirmation = true;

  final String? error;

  /// The email address must be confirmed first (after sign-up, or when
  /// signing in too early).
  final bool needsConfirmation;

  bool get ok => error == null;
}

/// Sign-in with Supabase Auth: email and password, phone code (when an SMS
/// provider is set up), Google, and sign-out. Only used when
/// [CloudConfig.isConfigured].
class AuthService {
  AuthService(this._auth);

  final GoTrueClient _auth;

  static Future<void> initialize() async {
    if (!CloudConfig.isConfigured) return;
    await Supabase.initialize(
      url: CloudConfig.url,
      publishableKey: CloudConfig.publishableKey,
    );
  }

  User? get user => _auth.currentUser;
  Stream<AuthState> get changes => _auth.onAuthStateChange;

  /// What a person should read for an auth error.
  static String friendly(Object e) {
    if (e is AuthException) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid login')) {
        return 'Wrong email or password.';
      }
      if (m.contains('signups not allowed') || m.contains('user not found')) {
        return 'No account with this email yet. Create one first.';
      }
      if (m.contains('already registered') || m.contains('already exists')) {
        return 'This email already has an account. Sign in instead.';
      }
      if (m.contains('not confirmed')) {
        return 'Confirm your email first: open the link we sent you.';
      }
      if (m.contains('password')) return e.message;
      if (m.contains('rate') || m.contains('too many')) {
        return 'Too many tries. Wait a minute and try again.';
      }
      if (m.contains('token') || m.contains('otp') || m.contains('expired')) {
        return 'That code is wrong or has expired. Ask for a new one.';
      }
      return e.message;
    }
    final s = '$e'.toLowerCase();
    if (s.contains('socket') || s.contains('network') || s.contains('host')) {
      return 'No internet connection. Check it and try again.';
    }
    return 'Something went wrong. Try again.';
  }

  Future<AuthResult> _run(Future<AuthResult> Function() f) async {
    try {
      return await f();
    } catch (e) {
      return AuthResult.fail(friendly(e));
    }
  }

  Future<AuthResult> signInWithEmail(String email, String password) => _run(
    () async {
      try {
        await _auth.signInWithPassword(email: email.trim(), password: password);
      } on AuthException catch (e) {
        if (e.message.toLowerCase().contains('not confirmed')) {
          return const AuthResult.unconfirmed();
        }
        rethrow;
      }
      return const AuthResult.ok();
    },
  );

  /// Confirms the email with the code from the sign-up email ([signup]),
  /// or signs in with the code from "Email me a code".
  Future<AuthResult> verifyEmailCode(
    String email,
    String code, {
    required bool signup,
  }) => _run(() async {
    await _auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: signup ? OtpType.signup : OtpType.email,
    );
    return const AuthResult.ok();
  });

  /// Sends the sign-up confirmation email again.
  Future<AuthResult> resendConfirmation(String email) => _run(() async {
    await _auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: CloudConfig.redirectUrl,
    );
    return const AuthResult.ok();
  });

  /// Emails a sign-in code (and link) to an existing account: no password
  /// needed.
  Future<AuthResult> sendEmailCode(String email) => _run(() async {
    await _auth.signInWithOtp(
      email: email.trim(),
      shouldCreateUser: false,
      emailRedirectTo: CloudConfig.redirectUrl,
    );
    return const AuthResult.ok();
  });

  Future<AuthResult> signUpWithEmail(String email, String password) =>
      _run(() async {
        final r = await _auth.signUp(
          email: email.trim(),
          password: password,
          emailRedirectTo: CloudConfig.redirectUrl,
        );
        return AuthResult.ok(needsConfirmation: r.session == null);
      });

  Future<AuthResult> resetPassword(String email) => _run(() async {
    await _auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: CloudConfig.redirectUrl,
    );
    return const AuthResult.ok();
  });

  /// Sends a 6-digit code by SMS. [phone] in international form (+91...).
  Future<AuthResult> sendPhoneCode(String phone) => _run(() async {
    await _auth.signInWithOtp(phone: phone.trim());
    return const AuthResult.ok();
  });

  Future<AuthResult> verifyPhoneCode(String phone, String code) =>
      _run(() async {
        await _auth.verifyOTP(
          phone: phone.trim(),
          token: code.trim(),
          type: OtpType.sms,
        );
        return const AuthResult.ok();
      });

  /// Opens Google in the browser; the app gets the session back through
  /// [CloudConfig.redirectUrl].
  Future<AuthResult> signInWithGoogle() => _run(() async {
    final started = await _auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: CloudConfig.redirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    return started
        ? const AuthResult.ok()
        : const AuthResult.fail('Could not open Google sign-in.');
  });

  /// After opening a password reset link.
  Future<AuthResult> updatePassword(String password) => _run(() async {
    await _auth.updateUser(UserAttributes(password: password));
    return const AuthResult.ok();
  });

  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // Offline: the local session is still removed.
    }
  }
}

/// Pure checks for the sign-in form, unit-tested.
abstract final class AuthInput {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  static String? email(String v) {
    if (v.trim().isEmpty) return 'Enter your email';
    return _email.hasMatch(v.trim()) ? null : 'Check the email address';
  }

  /// The code from a sign-in email or SMS: 6 to 10 digits.
  static String? code(String v) {
    final c = v.replaceAll(RegExp(r'\s'), '');
    if (c.isEmpty) return 'Enter the code from the email';
    return RegExp(r'^\d{6,10}$').hasMatch(c) ? null : 'The code is 6 digits';
  }

  static String? password(String v, {bool creating = false}) {
    if (v.isEmpty) return 'Enter your password';
    if (creating && v.length < 8) return 'At least 8 characters';
    return null;
  }

  /// International number: + and 8 to 15 digits. A 10-digit Indian mobile
  /// gets +91 in front.
  static String? normalizePhone(String v) {
    final digits = v.replaceAll(RegExp(r'[\s\-()]'), '');
    if (RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) return '+91$digits';
    if (RegExp(r'^\+\d{8,15}$').hasMatch(digits)) return digits;
    return null;
  }
}
