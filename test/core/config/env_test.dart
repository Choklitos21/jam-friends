import 'dart:convert';
import 'dart:io';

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

  test('una versión debug puede arrancar sin el cliente de Google', () {
    expect(Env.hasGoogleWebClientId, isFalse);
    expect(
      Env.ensureConfigured,
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          allOf(
            contains('SUPABASE_URL'),
            isNot(contains('GOOGLE_WEB_CLIENT_ID')),
          ),
        ),
      ),
    );
  });

  test('el Client ID vacío o de ejemplo no sirve para entrar', () {
    final example =
        jsonDecode(File('env/example.json').readAsStringSync()) as Map;
    expect(Env.isUsableGoogleWebClientId(''), isFalse);
    expect(
      Env.isUsableGoogleWebClientId(example['GOOGLE_WEB_CLIENT_ID'] as String),
      isFalse,
    );
    expect(Env.isUsableGoogleWebClientId('cliente-web'), isTrue);
  });
}
