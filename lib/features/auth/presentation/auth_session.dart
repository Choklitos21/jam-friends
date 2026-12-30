import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Session;

import '../../../core/config/env.dart';
import '../data/auth_repository.dart';

part 'auth_session.g.dart';

@Riverpod(keepAlive: true)
bool authAvailable(Ref ref) => Env.hasGoogleWebClientId;

@Riverpod(keepAlive: true)
bool authGuarded(Ref ref) => !kDebugMode || ref.watch(authAvailableProvider);

@Riverpod(keepAlive: true)
class AuthSession extends _$AuthSession {
  @override
  Session? build() {
    if (!ref.watch(authAvailableProvider)) return null;
    final repository = ref.watch(authRepositoryProvider);
    final subscription = repository.sessionChanges.listen(
      (session) => state = session,
      onError: (_) {},
    );
    ref.onDispose(subscription.cancel);
    return repository.currentSession;
  }
}
