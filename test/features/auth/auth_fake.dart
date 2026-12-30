import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yt_jam/features/auth/data/auth_repository.dart';

final fakeSession = fakeSessionWithMetadata({});

Session fakeSessionWithMetadata(
  Map<String, dynamic> metadata, {
  String? email,
}) => Session(
  accessToken: 'token-de-prueba',
  tokenType: 'bearer',
  user: User(
    id: 'usuario-de-prueba',
    appMetadata: {},
    userMetadata: metadata,
    email: email,
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  ),
);

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.currentSession});

  final changes = StreamController<Session?>.broadcast();
  var signIns = 0;
  Object? signOutError;
  late Completer<bool> pending;

  @override
  Session? currentSession;

  @override
  Stream<Session?> get sessionChanges => changes.stream;

  void emit(Session? session) => changes.add(currentSession = session);

  @override
  Future<bool> signInWithGoogle() {
    signIns++;
    return (pending = Completer()).future;
  }

  void succeed() {
    emit(fakeSession);
    pending.complete(true);
  }

  @override
  Future<void> signOut() async {
    if (signOutError case final error?) throw error;
    emit(null);
  }
}
