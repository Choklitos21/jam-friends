import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../domain/auth_failure.dart';
import 'nonce.dart';

part 'auth_repository.g.dart';

@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) => AuthRepository(
  auth: ref.watch(supabaseClientProvider).auth,
  google: GoogleSignIn.instance,
  serverClientId: Env.googleWebClientId,
);

class AuthRepository {
  AuthRepository({
    required this._auth,
    required this._google,
    required this._serverClientId,
  });

  static const _signInTimeout = Duration(seconds: 15);

  final GoTrueClient _auth;
  final GoogleSignIn _google;
  final String _serverClientId;
  final _nonce = generateNonce();
  Future<void>? _initialized;

  Session? get currentSession => _auth.currentSession;

  Stream<Session?> get sessionChanges =>
      _auth.onAuthStateChange.map((change) => change.session);

  Future<void> _ensureInitialized() async {
    try {
      await (_initialized ??= _google.initialize(
        serverClientId: _serverClientId,
        nonce: hashNonce(_nonce),
      ));
    } catch (_) {
      _initialized = null;
      rethrow;
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      await _ensureInitialized();
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) throw AuthFailure.configuration;
      await _auth
          .signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: idToken,
            nonce: _nonce,
          )
          .timeout(_signInTimeout);
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      throw switch (error.code) {
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          AuthFailure.configuration,
        _ => AuthFailure.unknown,
      };
    } on TimeoutException {
      throw AuthFailure.connection;
    } on AuthRetryableFetchException catch (error) {
      throw error.statusCode == null
          ? AuthFailure.connection
          : AuthFailure.unknown;
    } on AuthException catch (error) {
      throw const {'400', '401'}.contains(error.statusCode)
          ? AuthFailure.configuration
          : AuthFailure.unknown;
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw AuthFailure.unknown;
    }
  }

  Future<void> signOut() => Future.wait([_signOutSupabase(), _signOutGoogle()]);

  Future<void> _signOutSupabase() async {
    try {
      await _auth.signOut();
    } on AuthException {
      if (currentSession != null) rethrow;
    }
  }

  Future<void> _signOutGoogle() async {
    try {
      await _ensureInitialized();
      await _google.signOut();
    } on Exception {
      return;
    }
  }
}
