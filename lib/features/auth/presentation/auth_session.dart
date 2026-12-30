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

@riverpod
({String? name, String? photo, String? email})? accountDetails(Ref ref) {
  final user = ref.watch(authSessionProvider)?.user;
  if (user == null) return null;
  final metadata = user.userMetadata;
  final email = user.email?.trim();
  return (
    name: _accountField(metadata, const ['full_name', 'name', 'given_name']),
    photo: _accountField(metadata, const ['avatar_url', 'picture']),
    email: email == null || email.isEmpty ? null : email,
  );
}

String? _accountField(Map<String, dynamic>? metadata, List<String> keys) {
  for (final key in keys) {
    if (metadata?[key] case final String value when value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return null;
}
