import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yt_jam/features/auth/data/auth_repository.dart';
import 'package:yt_jam/features/auth/data/nonce.dart';
import 'package:yt_jam/features/auth/domain/auth_failure.dart';

import 'auth_fake.dart';

class _Auth extends Mock implements GoTrueClient {}

class _Google extends Mock implements GoogleSignIn {}

class _Account extends Mock implements GoogleSignInAccount {}

void main() {
  late _Auth auth;
  late _Google google;
  late _Account account;
  late AuthRepository repository;

  setUpAll(() => registerFallbackValue(OAuthProvider.google));

  setUp(() {
    auth = _Auth();
    google = _Google();
    account = _Account();
    repository = AuthRepository(
      auth: auth,
      google: google,
      serverClientId: 'cliente-web',
    );
    when(
      () => google.initialize(
        serverClientId: any(named: 'serverClientId'),
        nonce: any(named: 'nonce'),
      ),
    ).thenAnswer((_) async {});
    when(() => google.authenticate()).thenAnswer((_) async => account);
    when(() => google.signOut()).thenAnswer((_) async {});
    when(() => account.authentication)
        .thenReturn(const GoogleSignInAuthentication(idToken: 'id-token'));
    when(
      () => auth.signInWithIdToken(
        provider: any(named: 'provider'),
        idToken: any(named: 'idToken'),
        nonce: any(named: 'nonce'),
      ),
    ).thenAnswer((_) async => AuthResponse(session: fakeSession));
    when(() => auth.signOut()).thenAnswer((_) async {});
  });

  void failSupabase(Object error) => when(
    () => auth.signInWithIdToken(
      provider: any(named: 'provider'),
      idToken: any(named: 'idToken'),
      nonce: any(named: 'nonce'),
    ),
  ).thenThrow(error);

  void verifySupabaseNotCalled() => verifyNever(
    () => auth.signInWithIdToken(
      provider: any(named: 'provider'),
      idToken: any(named: 'idToken'),
      nonce: any(named: 'nonce'),
    ),
  );

  test('hashNonce es SHA-256 en hexadecimal y los nonces no se repiten', () {
    expect(
      hashNonce('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(generateNonce(), isNot(generateNonce()));
    expect(generateNonce().length, greaterThanOrEqualTo(43));
  });

  test('entra con el nonce original en Supabase y su hash en Google', () async {
    expect(await repository.signInWithGoogle(), isTrue);
    final hashed = verify(
      () => google.initialize(
        serverClientId: 'cliente-web',
        nonce: captureAny(named: 'nonce'),
      ),
    ).captured.single;
    final raw = verify(
      () => auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: 'id-token',
        nonce: captureAny(named: 'nonce'),
      ),
    ).captured.single;
    expect(hashed, hashNonce(raw as String));
  });

  test('inicializa Google una sola vez aunque haya varios intentos', () async {
    await repository.signInWithGoogle();
    await repository.signInWithGoogle();
    await repository.signOut();
    verify(
      () => google.initialize(
        serverClientId: any(named: 'serverClientId'),
        nonce: any(named: 'nonce'),
      ),
    ).called(1);
  });

  for (final synchronous in [true, false]) {
    test('reintenta la inicialización tras un fallo '
        '(${synchronous ? 'síncrono' : 'asíncrono'})', () async {
      var attempts = 0;
      when(
        () => google.initialize(
          serverClientId: any(named: 'serverClientId'),
          nonce: any(named: 'nonce'),
        ),
      ).thenAnswer((_) {
        if (++attempts > 1) return Future.value();
        if (synchronous) throw Exception('fallo');
        return Future.error(Exception('fallo'));
      });
      await expectLater(
        repository.signInWithGoogle(),
        throwsA(AuthFailure.unknown),
      );
      expect(await repository.signInWithGoogle(), isTrue);
      expect(attempts, 2);
    });
  }

  test('cancelar no es un error ni llama a Supabase', () async {
    when(() => google.authenticate()).thenThrow(
      const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
    );
    expect(await repository.signInWithGoogle(), isFalse);
    verifySupabaseNotCalled();
  });

  for (final (code, failure) in [
    (
      GoogleSignInExceptionCode.clientConfigurationError,
      AuthFailure.configuration,
    ),
    (
      GoogleSignInExceptionCode.providerConfigurationError,
      AuthFailure.configuration,
    ),
    (GoogleSignInExceptionCode.interrupted, AuthFailure.unknown),
    (GoogleSignInExceptionCode.unknownError, AuthFailure.unknown),
  ]) {
    test('Google ${code.name} se traduce a ${failure.name}', () async {
      when(() => google.authenticate())
          .thenThrow(GoogleSignInException(code: code));
      await expectLater(repository.signInWithGoogle(), throwsA(failure));
      verifySupabaseNotCalled();
    });
  }

  for (final token in [null, '']) {
    test('sin token de Google ($token) falla sin llamar a Supabase', () async {
      when(() => account.authentication)
          .thenReturn(GoogleSignInAuthentication(idToken: token));
      await expectLater(
        repository.signInWithGoogle(),
        throwsA(AuthFailure.configuration),
      );
      verifySupabaseNotCalled();
    });
  }

  for (final (name, error, failure) in [
    ('sin red', AuthRetryableFetchException(), AuthFailure.connection),
    (
      'servidor caído',
      AuthRetryableFetchException(statusCode: '503'),
      AuthFailure.unknown,
    ),
    (
      'token rechazado',
      const AuthApiException('x', statusCode: '400'),
      AuthFailure.configuration,
    ),
    (
      'clave no válida',
      const AuthApiException('x', statusCode: '401'),
      AuthFailure.configuration,
    ),
    (
      'cuenta bloqueada',
      const AuthApiException('x', statusCode: '403'),
      AuthFailure.unknown,
    ),
    ('error inesperado', StateError('x'), AuthFailure.unknown),
  ]) {
    test('Supabase: $name se traduce a ${failure.name}', () async {
      failSupabase(error);
      await expectLater(repository.signInWithGoogle(), throwsA(failure));
    });
  }

  testWidgets('Supabase sin respuesta agota el tiempo y permite reintentar', (
    tester,
  ) async {
    final late = Completer<AuthResponse>();
    var attempts = 0;
    when(
      () => auth.signInWithIdToken(
        provider: any(named: 'provider'),
        idToken: any(named: 'idToken'),
        nonce: any(named: 'nonce'),
      ),
    ).thenAnswer(
      (_) => ++attempts == 1
          ? late.future
          : Future.value(AuthResponse(session: fakeSession)),
    );
    Object? result;
    unawaited(
      repository.signInWithGoogle().then<void>(
        (value) => result = value,
        onError: (Object error) => result = error,
      ),
    );
    await tester.pump(const Duration(seconds: 14));
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(result, AuthFailure.connection);

    expect(await repository.signInWithGoogle(), isTrue);
    late.completeError(AuthRetryableFetchException());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('elegir cuenta en Google no tiene tiempo límite', (tester) async {
    final choosing = Completer<GoogleSignInAccount>();
    when(() => google.authenticate()).thenAnswer((_) => choosing.future);
    final result = repository.signInWithGoogle();
    await tester.pump(const Duration(minutes: 5));
    choosing.complete(account);
    expect(await result, isTrue);
  });

  test('salir en un proceso recién abierto inicializa Google antes', () async {
    await repository.signOut();
    verifyInOrder([
      () => google.initialize(
        serverClientId: 'cliente-web',
        nonce: any(named: 'nonce'),
      ),
      () => google.signOut(),
    ]);
  });

  test('salir cierra Google y Supabase', () async {
    await repository.signOut();
    verify(() => auth.signOut()).called(1);
    verify(() => google.signOut()).called(1);
  });

  test('salir sin red funciona si la sesión local ya se cerró', () async {
    when(() => auth.signOut()).thenThrow(AuthRetryableFetchException());
    when(() => google.signOut()).thenThrow(Exception('fallo'));
    when(() => auth.currentSession).thenReturn(null);
    await repository.signOut();
  });

  test('salir avisa si la sesión sigue abierta', () async {
    when(() => auth.signOut()).thenThrow(const AuthException('x'));
    when(() => auth.currentSession).thenReturn(fakeSession);
    await expectLater(repository.signOut(), throwsA(isA<AuthException>()));
  });

  test('expone la sesión de cada cambio', () async {
    when(() => auth.onAuthStateChange).thenAnswer(
      (_) => Stream.fromIterable([
        AuthState(AuthChangeEvent.signedIn, fakeSession),
        const AuthState(AuthChangeEvent.signedOut, null),
      ]),
    );
    expect(await repository.sessionChanges.toList(), [fakeSession, null]);
  });
}
