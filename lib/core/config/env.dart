import 'package:flutter/foundation.dart';

/// Compile-time configuration injected with
/// `flutter run --dart-define-from-file=env/dev.json`.
///
/// See `env/example.json` for the expected keys.
abstract final class Env {
  static const _exampleGoogleWebClientId =
      '000000000000-example.apps.googleusercontent.com';

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );
  static const inviteBaseUrl = String.fromEnvironment('INVITE_BASE_URL');
  static const spotifyClientId = String.fromEnvironment('SPOTIFY_CLIENT_ID');

  static const _all = {
    'SUPABASE_URL': supabaseUrl,
    'SUPABASE_PUBLISHABLE_KEY': supabasePublishableKey,
    'GOOGLE_WEB_CLIENT_ID': googleWebClientId,
    'INVITE_BASE_URL': inviteBaseUrl,
  };

  static bool get hasGoogleWebClientId =>
      isUsableGoogleWebClientId(googleWebClientId);

  static bool isUsableGoogleWebClientId(String value) =>
      value.isNotEmpty && value != _exampleGoogleWebClientId;

  /// Keys that were not provided at build time.
  static List<String> get missingKeys => [
    for (final entry in _all.entries)
      if (entry.value.isEmpty) entry.key,
  ];

  /// Throws a [StateError] listing every missing key, so a misconfigured
  /// build fails at startup instead of deep inside a feature. Debug builds may
  /// omit `GOOGLE_WEB_CLIENT_ID`, which leaves sign-in unavailable.
  static void ensureConfigured() {
    final missing = [
      for (final key in missingKeys)
        if (!kDebugMode || key != 'GOOGLE_WEB_CLIENT_ID') key,
    ];
    if (missing.isNotEmpty) {
      throw StateError(
        'Missing configuration: ${missing.join(', ')}. '
        'Run with --dart-define-from-file=env/dev.json '
        '(copy env/example.json to create it).',
      );
    }
  }
}
