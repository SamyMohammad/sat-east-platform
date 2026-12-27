import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;

/// Build-time configuration, injected with
/// `--dart-define-from-file=env/<flavor>.json`.
enum Flavor { dev, staging, prod }

abstract final class Env {
  static const String _flavor = String.fromEnvironment(
    'FLAVOR',
    defaultValue: 'dev',
  );

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// True on the Android/iOS build, the "access app" (Play policy, ADR-006):
  /// no activation or purchase UI and no teacher area. Web is never one.
  static bool get isAccessApp => accessAppOverride ?? !kIsWeb;

  /// Tests run on the VM (never web), so `test/flutter_test_config.dart` pins
  /// this to false; access-app tests pass `accessApp: true` explicitly.
  @visibleForTesting
  static bool? accessAppOverride;

  /// The Windows build, which lists the licences of its bundled video
  /// libraries (SEC-13).
  static bool get isWindowsApp =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// Native desktop platforms with student keyboard and mouse shortcuts.
  static bool get isNativeDesktop =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => true,
        _ => false,
      };

  /// Where "Contact your teacher" goes: a full `mailto:`, `https:` or `tel:`
  /// link. Public value (ADR-008). Empty → the button is not shown.
  static String get supportContact => supportContactOverride ?? _supportContact;

  static const String _supportContact = String.fromEnvironment(
    'SUPPORT_CONTACT',
  );

  @visibleForTesting
  static String? supportContactOverride;

  /// Purchase UI is web-only (ADR-006); the flag lets the web build opt in.
  static const bool enablePurchase = bool.fromEnvironment('ENABLE_PURCHASE');

  /// Public client keys (docs/05 §6, ADR-008). Empty → the service is off.
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// Commit SHA of the build; ties events to the uploaded source maps.
  static const String sentryRelease = String.fromEnvironment('SENTRY_RELEASE');

  static const String posthogKey = String.fromEnvironment('POSTHOG_KEY');

  static const String posthogHost = String.fromEnvironment(
    'POSTHOG_HOST',
    defaultValue: 'https://eu.i.posthog.com',
  );

  /// Cloudflare Turnstile site key (public by design). Empty → captcha off:
  /// no widget, no token, auth flows unchanged.
  static const String turnstileSiteKey = String.fromEnvironment(
    'TURNSTILE_SITE_KEY',
  );

  /// Origin of the web app (public, e.g. `https://sat-staging.pages.dev`).
  /// The mobile captcha loads its hosted page from `<this>/app-captcha/`, so
  /// Turnstile sees the web app's own hostname. Empty with a site key set
  /// shows the captcha's failed state, never "no captcha".
  static const String webAppUrl = String.fromEnvironment('WEB_APP_URL');

  /// Public base URL of the landing site, which serves the Terms and Privacy
  /// pages. Public value, safe to ship in the client (ADR-008).
  static const String landingUrl = String.fromEnvironment(
    'LANDING_URL',
    defaultValue: 'https://menshawy-landing.tech11.workers.dev',
  );

  /// Compile-time, so prod builds tree-shake dev-only code (e.g. the gallery).
  static const bool isProd = _flavor == 'prod';

  static Flavor get flavor => Flavor.values.byName(_flavor);

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.startsWith('<');
}
