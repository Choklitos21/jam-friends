import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/auth_repository.dart';
import '../domain/auth_failure.dart';
import 'auth_session.dart';
import 'login_screen.dart';

part 'login_page.g.dart';

@riverpod
class LoginController extends _$LoginController {
  @override
  ({bool loading, AuthFailure? failure}) build() =>
      (loading: false, failure: null);

  Future<void> continueWithGoogle() async {
    if (state.loading) return;
    state = (loading: true, failure: null);
    final link = ref.keepAlive();
    try {
      final signedIn = await ref
          .read(authRepositoryProvider)
          .signInWithGoogle();
      if (!signedIn) state = (loading: false, failure: null);
    } on AuthFailure catch (failure) {
      state = (loading: false, failure: failure);
    } finally {
      link.close();
    }
  }
}

class LoginPage extends ConsumerWidget {
  const LoginPage({
    super.key,
    this.onExit,
    this.exitTooltip = 'Volver al inicio',
  });

  final VoidCallback? onExit;
  final String exitTooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final login = ref.watch(loginControllerProvider);
    return LoginScreen(
      loading: login.loading,
      errorMessage: switch (login.failure) {
        null => null,
        AuthFailure.connection =>
          'Sin conexión. Revisa tu red y vuelve a pulsar Continuar con Google.',
        AuthFailure.configuration => 'El acceso con Google está mal configurado en esta versión de la app. Avisa a quien te la compartió.',
        AuthFailure.unknown => 'No se pudo entrar. Revisa tu conexión y vuelve a pulsar Continuar con Google.',
      },
      onContinue: ref.watch(authAvailableProvider)
          ? ref.read(loginControllerProvider.notifier).continueWithGoogle
          : null,
      onExit: onExit,
      exitTooltip: exitTooltip,
    );
  }
}
