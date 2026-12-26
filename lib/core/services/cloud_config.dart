/// Supabase settings, built in at release time by tool/package_apk.sh from
/// files outside the project (never committed). Without them the app runs
/// offline only: no sign-in screen, no sync (tests, CI, debug builds).
///
/// The publishable key is meant to ship inside apps: Row Level
/// Security in supabase_schema.sql is what keeps each user's data private.
abstract final class CloudConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');

  /// The project's publishable key (sb_publishable_...). Older projects'
  /// legacy anon key works too.
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Phone sign-in needs an SMS provider (Twilio, MessageBird, Vonage...)
  /// set up in Supabase, which is paid; off unless switched on at build.
  static const phoneLogin = bool.fromEnvironment('SUPABASE_PHONE_LOGIN');

  /// Codes in the sign-up and sign-in emails. Supabase only lets the email
  /// templates carry the code with a custom SMTP sender, so this stays off
  /// until that is set up: people tap the link in the email instead.
  static const emailCodes = bool.fromEnvironment('SUPABASE_EMAIL_CODES');

  /// Google sign-in needs the Google provider enabled in Supabase.
  static const googleLogin = bool.fromEnvironment('SUPABASE_GOOGLE_LOGIN');

  /// Where Supabase sends the browser back after Google sign-in, email
  /// confirmation and password reset links (registered in AndroidManifest
  /// and Info.plist, and in Supabase > Auth > URL Configuration). A URL
  /// scheme may not contain "_", so it is not the package id
  /// (com.fitone.app.fit_one).
  static const redirectUrl = 'com.fitone.app.fitone://login-callback';

  static const photoBucket = 'progress-photos';

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
}
