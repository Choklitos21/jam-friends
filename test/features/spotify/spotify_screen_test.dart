import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spotify_sdk/spotify_sdk.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show FunctionsHttpException;
import 'package:yt_jam/app.dart';
import 'package:yt_jam/core/router/app_router.dart';
import 'package:yt_jam/core/supabase/backend_health.dart';
import 'package:yt_jam/features/spotify/domain/spotify_demo.dart';
import 'package:yt_jam/features/spotify/presentation/spotify_demo_session.dart';
import 'package:yt_jam/features/spotify/presentation/spotify_screen.dart';

import 'spotify_fake.dart';

class _Search extends Mock implements SpotifySearch {}

void main() {
  late FakeSpotifyPlatform platform;
  late _Search search;
  late FakeSpotifyPreferences preferences;
  late Duration now;

  setUp(() {
    platform = FakeSpotifyPlatform();
    search = _Search();
    preferences = FakeSpotifyPreferences();
    now = Duration.zero;
  });

  tearDown(() async {
    await platform.close();
  });

  Widget screen({String clientId = 'id-de-prueba', bool fromHome = false}) =>
      ProviderScope(
        overrides: [
          spotifySessionProvider.overrideWith((ref) {
            final session = SpotifyDemoSession(
              clientId: clientId,
              search: search,
              preferences: preferences,
              platform: platform,
              now: () => now,
            );
            ref.onDispose(session.dispose);
            return session;
          }),
          backendHealthProvider.overrideWith((ref) async => DateTime.utc(2026)),
        ],
        child: fromHome
            ? const MusicJamApp()
            : const MaterialApp(home: SpotifyScreen()),
      );

  void position(
    int millis, {
    String uri = uriA,
    bool paused = false,
    bool canSeek = true,
  }) => platform.states.add(
    playback(millis, uri: uri, paused: paused, canSeek: canSeek),
  );

  testWidgets('la prueba es accesible desde inicio y avisa si falta el ID', (
    tester,
  ) async {
    await tester.pumpWidget(screen(clientId: '', fromHome: true));
    await tester.pumpAndSettle();
    await _tap(tester, 'Pruebas de desarrollo');
    await _tap(tester, 'Prueba de Spotify');
    expect(find.byType(SpotifyScreen), findsOneWidget);
    expect(
      find.text('Configura SPOTIFY_CLIENT_ID para probar Spotify.'),
      findsOneWidget,
    );
    expect(find.text('Conectar'), findsNothing);
    expect(Routes.devSpotify, '/dev/spotify');
  });

  for (final (error, message) in const [
    (
      SpotifySearchSessionRequired(),
      'Inicia sesión en Music Jam para buscar en Spotify.',
    ),
    (
      FunctionsHttpException(status: 401, details: {'code': 'UNAUTHORIZED'}),
      'Tu sesión ya no es válida. Cierra sesión y vuelve a entrar.',
    ),
  ]) {
    testWidgets('Buscar muestra el aviso de sesión: ${error.runtimeType}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 1600);
      addTearDown(tester.view.reset);
      when(() => search.search('café')).thenThrow(error);
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Canción o artista'),
        'café',
      );
      await _tap(tester, 'Buscar');
      expect(find.text(message), findsOneWidget);
      expect(find.byType(SpotifyScreen), findsOneWidget);
      expect(platform.authorization, isEmpty);
    });
  }

  testWidgets(
    'reabre con marca y conecta una vez por apertura sin pedir token',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      preferences.state.authorized = true;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(find.text('Conectado'), findsOneWidget);
      expect(platform.authorization, ['conectar']);

      await _tap(tester, 'Desconectar');
      await tester.pumpAndSettle();
      expect(find.text('Sin conectar'), findsOneWidget);
      expect(preferences.state.reads, 1);
      expect(platform.authorization, ['conectar']);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(find.text('Conectado'), findsOneWidget);
      expect(preferences.state.reads, 2);
      expect(platform.authorization, ['conectar', 'conectar']);
      expect(platform.tokenRequests, 0);

      when(() => search.search('café')).thenAnswer((_) async => []);
      await tester.enterText(
        find.widgetWithText(TextField, 'Canción o artista'),
        'café',
      );
      await _tap(tester, 'Buscar');
      expect(platform.authorization, ['conectar', 'conectar']);
      verify(() => search.search('café')).called(1);
    },
  );

  testWidgets(
    'salir mientras se lee la marca evita iniciar la conexión automática',
    (tester) async {
      final pending = preferences.state.pendingRead = Completer<bool?>();
      await tester.pumpWidget(screen());
      await tester.pump();
      expect(preferences.state.reads, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(platform.authorization, isEmpty);
      expect(platform.connections.hasListener, isFalse);
    },
  );

  testWidgets('conecta, busca, asigna A y B y controla su reproducción', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    when(() => search.search('café')).thenAnswer(
      (_) async => const [
        SpotifyDemoTrack(
          uri: uriA,
          title: 'Tema de prueba A',
          artist: 'Una',
          durationMs: 200000,
          isrc: 'ISRC123',
        ),
        SpotifyDemoTrack(
          uri: uriB,
          title: 'Tema de prueba B',
          artist: 'Dos',
          durationMs: 200000,
        ),
      ],
    );

    await tester.pumpWidget(screen());
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Reproducir A'),
          )
          .onPressed,
      isNull,
    );
    await _tap(tester, 'Conectar');
    expect(find.text('Conectado'), findsOneWidget);
    expect(platform.commands.single, (
      'id-de-prueba',
      'ytjam-spotify://callback',
    ));

    await tester.enterText(
      find.widgetWithText(TextField, 'Canción o artista'),
      ' café ',
    );
    await _tap(tester, 'Buscar');
    expect(find.text('Una · 200000 ms'), findsOneWidget);
    expect(find.text('ISRC: ISRC123'), findsOneWidget);
    expect(find.text('ISRC no informado'), findsOneWidget);
    expect(find.text('Contenido de Spotify'), findsNWidgets(2));
    expect(
      find.widgetWithText(
        SelectableText,
        'https://open.spotify.com/track/pruebaA',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('token-falso'), findsNothing);
    await _tap(tester, 'Asignar a A', index: 0);
    await _tap(tester, 'Asignar a B', index: 1);
    expect(find.text('A: Tema de prueba A'), findsOneWidget);
    expect(find.text('B: Tema de prueba B'), findsOneWidget);

    await _tap(tester, 'Reproducir A');
    expect(platform.commands.last, uriA);
    now = const Duration(milliseconds: 200);
    position(2000);
    await tester.pumpAndSettle();
    expect(find.text('Reproducir A: 200 ms'), findsOneWidget);

    now = const Duration(milliseconds: 450);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Posición informada: 2000 ms'), findsOneWidget);
    expect(find.text('Posición estimada: 2250 ms'), findsOneWidget);

    await _tap(tester, '+10 s');
    expect(platform.commands.last, 12250);
    now = const Duration(milliseconds: 500);
    position(2300);
    await tester.pumpAndSettle();
    expect(
      find.text('Saltar a 12250 ms: esperando confirmación.'),
      findsOneWidget,
    );
    now = const Duration(milliseconds: 600);
    position(12100);
    await tester.pumpAndSettle();
    expect(
      find.text('Saltar a 12250 ms: 150 ms · diferencia: -150 ms'),
      findsOneWidget,
    );

    await _tap(tester, '−10 s');
    now = const Duration(milliseconds: 650);
    position(2000);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Posición en segundos'),
      '300,5',
    );
    await _tap(tester, 'Ir a posición');
    position(200000);
    await tester.pumpAndSettle();

    await _tap(tester, 'Pausar');
    position(200000, paused: true);
    await tester.pumpAndSettle();
    await _tap(tester, 'Reanudar');
    position(800, paused: false);
    await tester.pumpAndSettle();
    await _tap(tester, 'Reproducir B');
    position(0, uri: uriB);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cambió la canción sin'), findsNothing);

    await _tap(tester, 'Desconectar');
    expect(find.text('Sin conectar'), findsOneWidget);
    expect(platform.commands.skip(1), [
      uriA,
      12250,
      2100,
      200000,
      'pause',
      'resume',
      uriB,
      'disconnect',
    ]);
    verify(() => search.search('café')).called(1);
  });

  testWidgets('una orden sin confirmar vence y se puede copiar el registro', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(screen());
    await _tap(tester, 'Conectar');
    position(1000);
    await tester.pumpAndSettle();
    await _tap(tester, 'Pausar');
    position(1250);
    await tester.pumpAndSettle();
    expect(find.text('Pausar: esperando confirmación.'), findsOneWidget);
    now = const Duration(seconds: 6);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Pausar: sin confirmar'), findsOneWidget);
    await _tap(tester, 'Copiar registro');
    expect(copied, contains('Pausar: sin confirmar'));
    expect(copied, isNot(contains('id-de-prueba')));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('distingue app ausente, falta de sesión y Premium', (
    tester,
  ) async {
    platform.installed = false;
    await tester.pumpWidget(screen());
    await _tap(tester, 'Conectar');
    expect(find.textContaining('Instala la app de Spotify'), findsOneWidget);
    expect(platform.commands, isEmpty);

    platform.installed = true;
    platform.connectError = const SpotifyGeneralException(
      'privado',
      code: 'NotLoggedInException',
    );
    await _tap(tester, 'Conectar');
    expect(find.textContaining('Inicia sesión'), findsOneWidget);
    expect(find.textContaining('privado'), findsNothing);

    platform.connectError = null;
    await _tap(tester, 'Conectar');
    platform.capabilities.add(Capabilities(canPlayOnDemand: false));
    position(0);
    await tester.pumpAndSettle();
    expect(find.textContaining('Spotify Premium'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '+10 s'))
          .onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('infiere el avance de Spotify y cancela la escucha al cerrar', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    await _tap(tester, 'Conectar');
    position(198000);
    await tester.pump();
    now = const Duration(seconds: 1);
    position(0, uri: uriB);
    await tester.pump();
    expect(
      find.textContaining('pasó a otra canción sin una orden'),
      findsOneWidget,
    );
    position(1000, uri: uriB, canSeek: false);
    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '+10 s'))
          .onPressed,
      isNull,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(platform.states.hasListener, isFalse);
    expect(platform.connections.hasListener, isFalse);
    expect(platform.capabilities.hasListener, isFalse);
    expect(platform.commands.last, 'disconnect');
  });

  testWidgets('cerrar durante la autorización impide iniciar App Remote', (
    tester,
  ) async {
    final pending = platform.tokenResponse = Completer<String>();
    await tester.pumpWidget(screen());
    await _tap(tester, 'Conectar');
    expect(platform.authorization, [('token', 'app-remote-control')]);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    pending.complete('token-falso');
    await tester.pumpAndSettle();
    expect(platform.commands, isEmpty);
    expect(platform.connections.hasListener, isFalse);
  });

  testWidgets(
    'desconecta si se cierra mientras App Remote aún está conectando',
    (tester) async {
      final pending = platform.connectResponse = Completer<bool>();
      await tester.pumpWidget(screen());
      await _tap(tester, 'Conectar');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(platform.commands.last, 'disconnect');
      expect(platform.states.hasListener, isFalse);
      expect(platform.connections.hasListener, isFalse);
    },
  );
}

Future<void> _tap(WidgetTester tester, String label, {int index = 0}) async {
  final button = find.text(label).at(index);
  if (!button.tryEvaluate()) {
    await tester.scrollUntilVisible(button, 220, maxScrolls: 20);
  }
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}
