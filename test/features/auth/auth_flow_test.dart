import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yt_jam/app.dart';
import 'package:yt_jam/core/router/app_router.dart';
import 'package:yt_jam/core/supabase/backend_health.dart';
import 'package:yt_jam/features/auth/data/auth_repository.dart';
import 'package:yt_jam/features/auth/domain/auth_failure.dart';
import 'package:yt_jam/features/auth/presentation/auth_session.dart';
import 'package:yt_jam/features/auth/presentation/login_screen.dart';

import 'auth_fake.dart';

void main() {
  late FakeAuthRepository repository;

  Future<void> open(
    WidgetTester tester, {
    bool signedIn = false,
    bool available = true,
    bool? guarded,
    String? link,
  }) async {
    repository = FakeAuthRepository(
      currentSession: signedIn ? fakeSession : null,
    );
    addTearDown(repository.changes.close);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    if (link != null) {
      tester.platformDispatcher.defaultRouteNameTestValue = link;
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          authAvailableProvider.overrideWithValue(available),
          if (guarded != null) authGuardedProvider.overrideWithValue(guarded),
          backendHealthProvider.overrideWith((ref) async => DateTime.utc(2026)),
        ],
        child: const MusicJamApp(),
      ),
    );
  }

  final button = find.byType(FilledButton);

  Object router(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MusicJamApp)))
          .read(appRouterProvider);

  testWidgets('entra tras el login y carga desde la primera pulsación', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    final before = router(tester);

    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(find.text('Entrando con Google…'), findsOneWidget);
    await tester.tap(button, warnIfMissed: false);
    expect(repository.signIns, 1);

    repository.succeed();
    await tester.pumpAndSettle();
    expect(find.text('Crear JAM'), findsOneWidget);
    expect(find.text('Login'), findsNothing);
    expect(router(tester), same(before));
  });

  testWidgets('la ruta pendiente se conserva durante el login', (tester) async {
    await open(tester, link: '/j/ABC123');
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(button);
    repository.succeed();
    await tester.pumpAndSettle();
    expect(find.text('Invitación ABC123'), findsOneWidget);
  });

  testWidgets('cancelar vuelve al estado normal y permite reintentar', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    repository.pending.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    await tester.tap(button);
    expect(repository.signIns, 2);
    repository.pending.complete(false);
    await tester.pumpAndSettle();
  });

  for (final (failure, message) in [
    (AuthFailure.connection, 'Sin conexión.'),
    (AuthFailure.configuration, 'mal configurado'),
    (AuthFailure.unknown, 'No se pudo entrar.'),
  ]) {
    testWidgets('muestra el error ${failure.name} y lo borra al reintentar', (
      tester,
    ) async {
      await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
      repository.pending.completeError(failure);
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);

      await tester.tap(button);
      await tester.pump();
      expect(find.textContaining(message), findsNothing);
      repository.pending.complete(false);
      await tester.pumpAndSettle();
    });
  }

  for (final retrying in [false, true]) {
    testWidgets('una sesión tardía entra sin errores '
        '${retrying ? 'durante' : 'antes de'} un reintento', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
      repository.pending.completeError(AuthFailure.connection);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin conexión.'), findsOneWidget);
      if (retrying) {
        await tester.tap(button);
        await tester.pump();
      }

      repository.emit(fakeSession);
      await tester.pumpAndSettle();
      expect(find.text('Crear JAM'), findsOneWidget);
      if (retrying) {
        repository.pending.completeError(AuthFailure.connection);
        await tester.pumpAndSettle();
        expect(find.text('Crear JAM'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Menú de cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Continuar con Google'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });
  }

  testWidgets('salir a las pruebas con el login en curso no inicia otro', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    await tester.tap(find.byTooltip('Abrir las pruebas'));
    await tester.pumpAndSettle();
    expect(find.text('Prueba de Spotify'), findsOneWidget);
    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Entrando con Google…'), findsOneWidget);
    expect(repository.signIns, 1);
    repository.pending.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Continuar con Google'), findsOneWidget);
  });

  testWidgets('Inicio lee nombre y foto de la sesión actual', (tester) async {
    await open(tester, signedIn: true);
    repository.emit(
      fakeSessionWithMetadata({
        'full_name': '  Lucía Torres  ',
        'avatar_url': 'https://example.com/lucia.png',
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola, Lucía'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, 'https://example.com/lucia.png');
    expect(find.text('LT'), findsOneWidget);
    repository.emit(fakeSessionWithMetadata({'name': 'Eva Ruiz'}));
    await tester.pumpAndSettle();
    expect(find.text('Hola, Eva'), findsOneWidget);
    expect(find.text('ER'), findsOneWidget);
  });

  testWidgets('Inicio muestra el correo de la sesión en el menú', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    repository.emit(fakeSessionWithMetadata({}, email: 'cuenta@example.com'));
    await tester.pumpAndSettle();
    expect(find.text('cuenta@example.com'), findsNothing);
    await tester.tap(find.byTooltip('Menú de cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('cuenta@example.com'), findsOneWidget);
  });

  testWidgets('Inicio usa given_name tras nombres en blanco', (tester) async {
    await open(tester, signedIn: true);
    repository.emit(
      fakeSessionWithMetadata({
        'full_name': ' ',
        'name': '\t',
        'given_name': ' Ada ',
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola, Ada'), findsOneWidget);
  });

  testWidgets('Inicio usa picture cuando avatar_url está en blanco', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    repository.emit(
      fakeSessionWithMetadata({
        'avatar_url': ' ',
        'picture': ' https://example.com/ada.png ',
      }),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, 'https://example.com/ada.png');
  });

  testWidgets('Inicio ignora nombre, foto y correo si solo tienen espacios', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    repository.emit(
      fakeSessionWithMetadata({
        'full_name': ' ',
        'name': ' ',
        'given_name': ' ',
        'avatar_url': ' ',
        'picture': ' ',
      }, email: ' '),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    await tester.tap(find.byTooltip('Menú de cuenta'));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuDivider), findsNothing);
  });

  testWidgets('si falla cerrar sesión avisa y permite reintentar', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    repository.signOutError = AuthFailure.connection;
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menú de cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo cerrar sesión. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Crear JAM'), findsOneWidget);
    expect(tester.takeException(), isNull);
    repository.signOutError = null;
    await tester.tap(find.byTooltip('Menú de cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('con sesión guardada no se ve el login', (tester) async {
    await open(tester, signedIn: true);
    expect(find.byType(LoginScreen), findsNothing);
    await tester.pump();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Crear JAM'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('cerrar sesión vuelve al login sin recrear el router', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    await tester.pumpAndSettle();
    final before = router(tester);
    await tester.tap(find.byTooltip('Menú de cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(router(tester), same(before));
  });

  testWidgets('perder la sesión en una pantalla abierta lleva al login', (
    tester,
  ) async {
    await open(tester, signedIn: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pruebas de desarrollo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JAM demo'));
    await tester.pumpAndSettle();
    repository.emit(null);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('un error del stream no cierra la sesión', (tester) async {
    await open(tester, signedIn: true);
    await tester.pumpAndSettle();
    repository.changes.addError(Exception('sin red'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Crear JAM'), findsOneWidget);
  });

  testWidgets('debug sin configurar no bloquea ni permite entrar', (
    tester,
  ) async {
    await open(tester, available: false);
    await tester.pumpAndSettle();
    expect(find.text('Crear JAM'), findsOneWidget);
    expect(find.byTooltip('Menú de cuenta'), findsNothing);
    await tester.tap(find.text('Pruebas de desarrollo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.textContaining('aún no disponible'), findsOneWidget);
  });

  testWidgets('con el guard activo y sin configurar se queda en el login', (
    tester,
  ) async {
    await open(tester, available: false, guarded: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('aún no disponible'), findsOneWidget);
  });
}
