import 'package:flutter_test/flutter_test.dart';
import 'package:yt_jam/core/config/env.dart';

void main() {
  test('reports every key missing when no dart-defines are given', () {
    expect(Env.missingKeys, [
      'SUPABASE_URL',
      'SUPABASE_PUBLISHABLE_KEY',
      'GOOGLE_WEB_CLIENT_ID',
      'INVITE_BASE_URL',
    ]);
    expect(Env.ensureConfigured, throwsStateError);
  });
}
