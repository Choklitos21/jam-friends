import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spotify_sdk/spotify_sdk.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yt_jam/features/spotify/data/spotify_function_search.dart';
import 'package:yt_jam/features/spotify/domain/spotify_demo.dart';
import 'package:yt_jam/features/spotify/presentation/spotify_demo_session.dart';

import 'spotify_fake.dart';

class _MockSearch extends Mock implements SpotifySearch {}

class _MockClient extends Mock implements SupabaseClient {}

class _MockFunctions extends Mock implements FunctionsClient {}

class _MockAuth extends Mock implements GoTrueClient {}

class _MockSession extends Mock implements Session {}

const _searchResponse = [
  {
    'providerRefs': {
      'spotify': {
        'id': 'pruebaA',
        'uri': uriA,
        'durationMs': 200000,
        'isrc': 'ISRC123',
      },
    },
    'title': 'Canción entrañable',
    'artist': 'Una, Dos',
    'imageUrl': 'https://i.scdn.co/image/prueba',
    'durationMs': 200000,
  },
  null,
  {
    'providerRefs': {
      'spotify': {'id': 'pruebaB', 'uri': uriB, 'durationMs': null},
    },
    'title': 'Otra',
    'artist': 'Tres',
    'imageUrl': null,
    'durationMs': null,
  },
];

void main() {
  test('la estimación suma tiempo solo al sonar y respeta los límites', () {
    const received = Duration(seconds: 2);
    final sample = SpotifySample(playback(3500), received);
    expect(sample.estimatedPosition(const Duration(seconds: 4)), 5500);
    expect(sample.estimatedPosition(Duration.zero), 3500);
    expect(sample.estimatedPosition(const Duration(hours: 1)), 200000);
    expect(sample.clampPosition(-1000), 0);
    final paused = SpotifySample(playback(3500, paused: true), received);
    expect(paused.estimatedPosition(const Duration(seconds: 6)), 3500);
    expect(
      SpotifySample(playback(0, duration: 0), received).clampPosition(5000),
      5000,
    );
  });

  test('infiere final, repetición y avance por la posición anterior', () {
    final previous = SpotifySample(playback(190000), Duration.zero);
    const after = Duration(seconds: 10);
    SpotifyTransition? observe(
      PlayerState current, {
      bool play = false,
      int? seek,
      bool pause = false,
    }) => detectSpotifyTransition(
      previous,
      current,
      after,
      manualPlay: play,
      recentSeekMs: seek,
      manualPause: pause,
    );
    expect(
      observe(playback(850, uri: uriB)),
      SpotifyTransition.automaticChange,
    );
    expect(observe(playback(200000, paused: true)), SpotifyTransition.ended);
    expect(observe(playback(0)), SpotifyTransition.repeated);
    expect(
      observe(playback(0, uri: null, paused: true)),
      SpotifyTransition.ended,
    );
    expect(observe(playback(0, uri: uriB), play: true), isNull);
    expect(observe(playback(0), seek: 0), isNull);
    expect(observe(playback(0), seek: 199000), SpotifyTransition.repeated);
    expect(observe(playback(200000, paused: true), pause: true), isNull);
    expect(observe(playback(195000, paused: true)), isNull);
    expect(
      detectSpotifyTransition(
        previous,
        playback(100, uri: uriB),
        Duration.zero,
        manualPlay: false,
      ),
      SpotifyTransition.otherChange,
    );
  });

  test(
    'detecta repetición con una única muestra inicial y respeta playbackSpeed',
    () {
      final previous = SpotifySample(playback(0), Duration.zero);
      expect(
        detectSpotifyTransition(
          previous,
          playback(0),
          const Duration(seconds: 200),
          manualPlay: false,
        ),
        SpotifyTransition.repeated,
      );
      expect(
        SpotifySample(
          playback(5000, speed: 0),
          Duration.zero,
        ).estimatedPosition(const Duration(seconds: 2)),
        5000,
      );
      expect(
        SpotifySample(
          playback(5000, speed: 1.5),
          Duration.zero,
        ).estimatedPosition(const Duration(seconds: 2)),
        8000,
      );
    },
  );

  group('sesión de diagnóstico', () {
    late FakeSpotifyPlatform platform;
    late _MockSearch search;
    late SpotifyDemoSession session;
    late FakeSpotifyPreferences preferences;
    late Duration now;
    setUp(() {
      platform = FakeSpotifyPlatform();
      search = _MockSearch();
      now = Duration.zero;
      preferences = FakeSpotifyPreferences();
      session = SpotifyDemoSession(
        clientId: 'id-privado',
        preferences: preferences,
        search: search,
        platform: platform,
        now: () => now,
      );
    });
    tearDown(() async {
      session.dispose();
      await platform.close();
    });

    test('autoriza en primer plano antes de App Remote y buscar no pide otro token', () async {
      await session.connect();
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
      ]);
      when(() => search.search('café')).thenAnswer((_) async => []);
      await session.search('café');
      expect(platform.tokenRequests, 1);
      expect(preferences.state.writes, [
        ('spotify_app_remote_authorized', true),
      ]);
      verify(() => search.search('café')).called(1);
    });

    test(
      'si falla leer la marca, Conectar autoriza y completa la conexión',
      () async {
        preferences.state.authorized = true;
        preferences.state.readError = StateError('lectura fallida');
        await session.connect(onlyIfAuthorized: true);
        expect(platform.authorization, isEmpty);
        expect(session.connection, SpotifyConnection.disconnected);
        expect(session.remoteError, isNull);

        await session.connect();
        expect(platform.authorization, [
          ('token', 'app-remote-control'),
          'conectar',
        ]);
        expect(session.connection, SpotifyConnection.connected);
        expect(session.remoteError, isNull);
      },
    );

    test(
      'si falla guardar true, la sesión sigue conectada sin error de Spotify',
      () async {
        preferences.state.writeError = StateError('escritura fallida');
        await session.connect();
        expect(preferences.state.writes, [
          ('spotify_app_remote_authorized', true),
        ]);
        expect(preferences.state.authorized, isNull);
        expect(session.connection, SpotifyConnection.connected);
        expect(session.remoteError, isNull);
        expect(session.canControl, isTrue);
      },
    );

    test('si falla guardar false, conserva el aviso y la sesión vuelve a autorizar', () async {
      preferences.state.authorized = true;
      preferences.state.writeError = StateError('escritura fallida');
      platform.connectError = const SpotifyAuthenticationException(
        '',
        code: 'AuthenticationFailedException',
      );
      await session.connect(onlyIfAuthorized: true);
      expect(session.connection, SpotifyConnection.disconnected);
      expect(session.remoteError, contains('Pulsa Conectar'));
      expect(preferences.state.authorized, isTrue);
      expect(preferences.state.writes, [
        ('spotify_app_remote_authorized', false),
      ]);
      expect(platform.authorization, ['conectar']);

      platform.connectError = null;
      preferences.state.writeError = null;
      await session.connect();
      expect(platform.authorization, [
        'conectar',
        ('token', 'app-remote-control'),
        'conectar',
      ]);
      expect(session.connection, SpotifyConnection.connected);
      expect(session.remoteError, isNull);
    });

    test('sin marca, un error de App Remote deja la primera autorización sin guardar', () async {
      platform.connectError = const SpotifyGeneralException(
        '',
        code: 'OfflineModeException',
      );
      await session.connect();
      expect(session.connection, SpotifyConnection.disconnected);
      expect(preferences.state.writes, isEmpty);
    });

    test('reintentar tras un fallo ajeno a la autorización pide otro token solo después de una hora', () async {
      platform.connectError = const SpotifyGeneralException(
        '',
        code: 'OfflineModeException',
      );
      await session.connect();
      expect(platform.tokenRequests, 1);
      now = const Duration(minutes: 59, seconds: 59);
      await session.connect();
      expect(platform.tokenRequests, 1);
      now = const Duration(hours: 1);
      await session.connect();
      expect(platform.tokenRequests, 2);
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
        'conectar',
        ('token', 'app-remote-control'),
        'conectar',
      ]);
    });

    for (final code in [
      'UserNotAuthorizedException',
      'AuthenticationFailedException',
      'AppRemoteTimeout',
    ]) {
      test(
        'con marca, $code pide pulsar Conectar y solo entonces vuelve a autorizar',
        () async {
          preferences.state.authorized = true;
          platform.connectError = SpotifyGeneralException('', code: code);
          await session.connect(onlyIfAuthorized: true);
          expect(session.connection, SpotifyConnection.disconnected);
          expect(session.remoteError, contains('Pulsa Conectar'));
          expect(preferences.state.writes, [
            ('spotify_app_remote_authorized', false),
          ]);
          expect(platform.authorization, ['conectar']);

          platform.connectError = null;
          await session.connect();
          expect(session.connection, SpotifyConnection.connected);
          expect(preferences.state.authorized, isTrue);
          expect(platform.authorization, [
            'conectar',
            ('token', 'app-remote-control'),
            'conectar',
          ]);
        },
      );
    }

    testWidgets(
      'un timeout real con marca borra la autorización sin abrir la ventana',
      (tester) async {
        preferences.state.authorized = true;
        final late = platform.connectResponse = Completer<bool>();
        final connecting = session.connect(onlyIfAuthorized: true);
        await tester.pump();
        await tester.pump(const Duration(seconds: 15));
        await connecting;
        expect(session.connection, SpotifyConnection.disconnected);
        expect(session.remoteError, contains('Pulsa Conectar'));
        expect(preferences.state.authorized, isFalse);
        expect(platform.tokenRequests, 0);
        late.complete(false);
        await tester.pump();
      },
    );

    test('sin red o sin Spotify conserva la marca', () async {
      preferences.state.authorized = true;
      platform.connectError = const SpotifyGeneralException(
        '',
        code: 'OfflineModeException',
      );
      await session.connect(onlyIfAuthorized: true);
      expect(session.connection, SpotifyConnection.disconnected);
      expect(preferences.state.authorized, isTrue);
      platform.installed = false;
      await session.connect();
      expect(preferences.state.authorized, isTrue);
      expect(preferences.state.writes, isEmpty);
      expect(platform.tokenRequests, 0);
    });

    test('Desconectar conserva la marca y permite reconectar y buscar sin autorizar', () async {
      await session.connect();
      await session.disconnect();
      expect(preferences.state.authorized, isTrue);
      await session.connect();
      expect(session.connection, SpotifyConnection.connected);
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
        'conectar',
      ]);
      when(() => search.search('café')).thenAnswer((_) async => []);
      await session.search('café');
      expect(platform.tokenRequests, 1);
      verify(() => search.search('café')).called(1);
    });

    test('busca sin conectar y sin pedir autorización a Spotify', () async {
      when(() => search.search('café con leche'))
          .thenAnswer((_) async => parseSpotifySearch(_searchResponse));
      await session.search('  café \n con   leche ');
      expect(session.results, hasLength(2));
      expect(session.searchError, isNull);
      expect(session.connection, SpotifyConnection.disconnected);
      expect(platform.authorization, isEmpty);
      expect(platform.commands, isEmpty);
      expect(preferences.state.reads, 0);
    });

    test(
      'exige entre 2 y 100 caracteres antes de llamar a la función',
      () async {
        for (final query in ['', ' a ', 'a' * 101]) {
          await session.search(query);
          expect(session.searchError, 'Escribe entre 2 y 100 caracteres.');
        }
        verifyNever(() => search.search(any()));
      },
    );

    test('ningún error de búsqueda pide autorización a Spotify', () async {
      for (final (error, message) in <(Exception, String)>[
        (
          const FunctionsHttpException(status: 401),
          'Tu sesión ya no es válida',
        ),
        (const FunctionsHttpException(status: 502), 'completar la búsqueda'),
        (const FormatException(), 'completar la búsqueda'),
        (const FunctionsFetchException(details: 'privado'), 'conexión'),
        (TimeoutException('privado'), 'conexión'),
        (const SpotifyRateLimitException(''), 'Demasiadas búsquedas'),
      ]) {
        when(() => search.search(any())).thenThrow(error);
        await session.search('café');
        expect(session.searchError, contains(message));
      }
      expect(session.measurementLog, contains('HTTP 502'));
      expect(session.measurementLog, isNot(contains('privado')));
      expect(session.measurementLog, isNot(contains('café')));
      expect(platform.authorization, isEmpty);
    });

    test(
      'distingue un fallo de autorización de un rechazo de App Remote',
      () async {
        platform.tokenError = const SpotifyUserCancelledException('');
        await session.connect();
        expect(session.connection, SpotifyConnection.disconnected);
        expect(session.remoteError, contains('cancelada'));
        platform.tokenError = const SpotifyAuthenticationException(
          'access_denied',
          code: 'authenticationError',
        );
        await session.connect();
        expect(session.connection, SpotifyConnection.disconnected);
        expect(session.remoteError, contains('denegó'));
        expect(platform.commands, isEmpty);

        platform.tokenError = null;
        platform.connectError = const SpotifyAuthenticationException(
          '',
          code: 'UserNotAuthorizedException',
        );
        await session.connect();
        expect(session.connection, SpotifyConnection.disconnected);
        expect(platform.tokenRequests, 1);
        platform.connectError = null;
        await session.connect();
        expect(session.connection, SpotifyConnection.connected);
        expect(platform.tokenRequests, 2);
      },
    );

    testWidgets('vence a los 15 s, reintenta y cierra el primer éxito tardío', (
      tester,
    ) async {
      final late = platform.connectResponse = Completer<bool>();
      final first = session.connect();
      await tester.pump();
      await tester.pump(const Duration(seconds: 15));
      await first;
      expect(session.connection, SpotifyConnection.disconnected);
      expect(session.remoteError, contains('15 s'));
      expect(session.measurementLog, contains('AppRemoteTimeout'));

      final retry = platform.connectResponse = Completer<bool>();
      final second = session.connect();
      await tester.pump();
      late.complete(true);
      await tester.pump();
      expect(platform.commands.last, 'disconnect');
      expect(session.connection, SpotifyConnection.connecting);
      retry.complete(true);
      await second;
      expect(session.connection, SpotifyConnection.connected);
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
        ('token', 'app-remote-control'),
        'conectar',
      ]);
    });

    testWidgets(
      'si el éxito tardío pisa un reintento conectado, limpia y permite volver a conectar',
      (tester) async {
        final late = platform.connectResponse = Completer<bool>();
        final first = session.connect();
        await tester.pump();
        await tester.pump(const Duration(seconds: 15));
        await first;
        platform.connectResponse = null;
        await session.connect();
        expect(session.connection, SpotifyConnection.connected);
        late.complete(true);
        await tester.pump();
        expect(session.connection, SpotifyConnection.disconnected);
        expect(platform.commands.last, 'disconnect');
        expect(session.remoteError, contains('llegó tarde'));
        await session.connect();
        expect(session.connection, SpotifyConnection.connected);
        expect(platform.tokenRequests, 2);
      },
    );

    test('la consulta tras un seek corto descarta la muestra anterior y establece otra', () async {
      await session.connect();
      platform.states.add(playback(3000));
      await Future<void>.delayed(Duration.zero);
      await session.seek(4500);
      platform.playerStateQuery = () async => playback(4500);
      await session.queryPosition();
      expect(session.positionCount, 0);
      expect(
        session.measurementLog,
        contains('muestra anterior a un seek no verificable'),
      );
      await session.queryPosition();
      expect(session.positionCount, 1);
    });

    test('ignora pausa al reproducir, acepta relinking y confirma la recarga cerca de cero', () async {
      await session.connect();
      final track = parseSpotifySearch(_searchResponse).first;
      await session.play(track, 'A');
      platform.states.add(playback(0, paused: true));
      await Future<void>.delayed(Duration.zero);
      expect(session.awaitingState, 'Reproducir A');
      platform.states.add(playback(2000, uri: uriB, linkedFromUri: uriA));
      await Future<void>.delayed(Duration.zero);
      expect(session.awaitingState, isNull);
      await session.play(track, 'A');
      platform.states.add(playback(2500, uri: uriB, linkedFromUri: uriA));
      await Future<void>.delayed(Duration.zero);
      expect(session.awaitingState, 'Reproducir A');
      platform.states.add(playback(150, uri: uriB, linkedFromUri: uriA));
      await Future<void>.delayed(Duration.zero);
      expect(session.awaitingState, isNull);
    });

    test(
      'la consulta mide delta frente al punto medio y guarda la ida y vuelta',
      () async {
        await session.connect();
        platform.states.add(playback(3000));
        await Future<void>.delayed(Duration.zero);
        now = const Duration(seconds: 1);
        final response = Completer<PlayerState?>();
        platform.playerStateQuery = () => response.future;
        final reading = session.queryPosition();
        now = const Duration(milliseconds: 1200);
        response.complete(playback(4160));
        await reading;
        expect(session.positionCount, 1);
        expect(session.medianPositionDelta, 60);
        expect(session.maxAbsolutePositionDelta, 60);
        expect(session.measurementLog, contains('ida y vuelta 200 ms'));
        expect(session.estimatedPosition, 4260);
      },
    );

    test('excluye la consulta iniciada con un seek pendiente aunque se confirme después', () async {
      await session.connect();
      platform.states.add(playback(3000));
      await Future<void>.delayed(Duration.zero);
      await session.seek(13000);
      platform.playerStateQuery = () async => playback(3500);
      await session.queryPosition();
      expect(session.positionCount, 0);
      expect(session.measurementLog, contains('excluida: orden en curso'));
      expect(session.awaitingState, 'Saltar a 13000 ms');
      final response = Completer<PlayerState?>();
      platform.playerStateQuery = () => response.future;
      final reading = session.queryPosition();
      platform.states.add(playback(13000));
      await Future<void>.delayed(Duration.zero);
      response.complete(playback(13050));
      await reading;
      expect(session.awaitingState, isNull);
      expect(session.positionCount, 0);
      expect(session.sample?.state.playbackPosition, 13000);
    });

    test(
      'excluye una consulta en pausa y un seek corto no produce medición',
      () async {
        await session.connect();
        platform.states.add(playback(3000, paused: true));
        await Future<void>.delayed(Duration.zero);
        platform.playerStateQuery = () async => playback(3100, paused: true);
        await session.queryPosition();
        expect(session.positionCount, 0);
        expect(
          session.measurementLog,
          contains('excluida: reproducción en pausa'),
        );
        await session.seek(5000);
        expect(platform.commands.last, 5000);
        expect(session.awaitingState, isNull);
        expect(
          session.measurements.first.text,
          'Saltar a 5000 ms: no verificable',
        );
      },
    );

    testWidgets('una consulta sin respuesta vence y libera la siguiente', (
      tester,
    ) async {
      await session.connect();
      platform.playerStateQuery = () => Completer<PlayerState?>().future;
      final reading = session.queryPosition();
      expect(session.canQueryPosition, isFalse);
      await tester.pump(const Duration(seconds: 5));
      await reading;
      expect(session.canQueryPosition, isTrue);
      expect(session.measurementLog, contains('tiempo de espera agotado'));
    });

    test('limpia la reproducción al perder la conexión, permite reconectar y limpia si falla disconnect', () async {
      await session.connect();
      platform.states.add(playback(5000));
      await Future<void>.delayed(Duration.zero);
      expect(session.sample, isNotNull);
      session.setPeriodicPolling(true);
      expect(session.periodicPolling, isTrue);
      platform.connections.add(
        ConnectionStatus(
          null,
          'SpotifyDisconnectedException',
          null,
          connected: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(session.sample, isNull);
      expect(session.periodicPolling, isFalse);
      expect(session.connection, SpotifyConnection.disconnected);
      await session.connect();
      expect(session.connection, SpotifyConnection.connected);
      platform.disconnectError = const SpotifyGeneralException(
        'detalle privado',
        code: 'errorDisconnecting',
      );
      await session.disconnect();
      expect(session.connection, SpotifyConnection.disconnected);
      expect(session.remoteError, contains('errorDisconnecting'));
      expect(session.remoteError, isNot(contains('detalle privado')));
    });

    test('conserva la búsqueda en curso al desconectar', () async {
      await session.connect();
      final response = Completer<List<SpotifyDemoTrack>>();
      when(() => search.search(any())).thenAnswer((_) => response.future);
      final searching = session.search('café');
      await session.disconnect();
      response.complete(parseSpotifySearch(_searchResponse));
      await searching;
      expect(session.results, hasLength(2));
      expect(session.measurementLog, contains('Se solicitó un token'));
      expect(session.measurementLog, isNot(contains('token-falso')));
      expect(session.measurementLog, isNot(contains('id-privado')));
    });
  });

  test('ignora la búsqueda tardía tras salir', () async {
    final platform = FakeSpotifyPlatform();
    addTearDown(platform.close);
    final search = _MockSearch();
    final session = SpotifyDemoSession(
      clientId: 'id',
      preferences: FakeSpotifyPreferences(),
      search: search,
      platform: platform,
    );
    final response = Completer<List<SpotifyDemoTrack>>();
    when(() => search.search(any())).thenAnswer((_) => response.future);
    final searching = session.search('café');
    session.dispose();
    response.complete(parseSpotifySearch(_searchResponse));
    await searching;
    expect(session.results, isNull);
  });

  test('traduce códigos nativos y no muestra detalles del SDK', () {
    expect(
      spotifyErrorMessage(
        const SpotifyGeneralException(
          'NETWORK_ERROR',
          code: 'authenticationError',
        ),
      ),
      contains('sin conexión'),
    );
    expect(
      spotifyErrorMessage(
        const SpotifyGeneralException(
          'access_denied',
          code: 'authenticationError',
        ),
      ),
      contains('denegó'),
    );
    const errors = {
      'NotLoggedInException': 'Inicia sesión',
      'UserNotAuthorizedException': 'denegó el acceso',
      'OfflineModeException': 'sin conexión',
      'SpotifyDisconnectedException': 'Se perdió la conexión',
    };
    for (final entry in errors.entries) {
      final error = SpotifyGeneralException('dato privado', code: entry.key);
      expect(spotifyErrorMessage(error), contains(entry.value));
      expect(spotifyErrorMessage(error), isNot(contains('dato privado')));
    }
    expect(
      spotifyErrorMessage(const SpotifyNotInstalledException('')),
      contains('Instala'),
    );
    expect(
      spotifyErrorMessage(const SpotifyPremiumRequiredException('')),
      contains('Premium'),
    );
    expect(
      spotifyErrorMessage(const SpotifyUserCancelledException('')),
      contains('cancelada'),
    );
  });

  group('búsqueda con la Edge Function', () {
    late _MockFunctions functions;
    late _MockAuth auth;
    late SpotifyFunctionSearch search;
    setUp(() {
      functions = _MockFunctions();
      final client = _MockClient();
      auth = _MockAuth();
      final session = _MockSession();
      when(() => session.isExpired).thenReturn(false);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.getSession()).thenAnswer((_) async => session);
      when(() => client.auth).thenReturn(auth);
      when(() => client.functions).thenReturn(functions);
      search = SpotifyFunctionSearch(client);
    });

    Future<FunctionResponse> invoke() =>
        functions.invoke('spotify-search', body: {'q': 'café & música'});

    const signInMessage = 'Inicia sesión en Music Jam para buscar en Spotify.';
    const invalidMessage =
        'Tu sesión ya no es válida. Cierra sesión y vuelve a entrar.';
    const retryMessage =
        'No se pudo verificar tu sesión. Inténtalo de nuevo en unos instantes.';

    test('sin sesión no invoca la función y pide iniciar sesión', () async {
      when(() => auth.currentSession).thenReturn(null);
      await expectLater(
        search.search('café & música'),
        throwsA(
          isA<SpotifySearchSessionRequired>().having(
            spotifyErrorMessage,
            'mensaje',
            signInMessage,
          ),
        ),
      );
      verifyZeroInteractions(functions);
    });

    test('sesión caducada sin refresh token pide iniciar sesión', () async {
      final session = _MockSession();
      when(() => session.isExpired).thenReturn(true);
      when(() => session.refreshToken).thenReturn(null);
      when(() => auth.currentSession).thenReturn(session);
      await expectLater(
        search.search('café & música'),
        throwsA(
          isA<SpotifySearchSessionRequired>().having(
            spotifyErrorMessage,
            'mensaje',
            signInMessage,
          ),
        ),
      );
      verifyZeroInteractions(functions);
    });

    test(
      '401 de la función orienta a cerrar sesión y volver a entrar',
      () async {
        when(invoke).thenThrow(
          const FunctionsHttpException(
            status: 401,
            details: {'code': 'UNAUTHORIZED'},
          ),
        );
        await expectLater(
          search.search('café & música'),
          throwsA(
            isA<FunctionException>().having(
              spotifyErrorMessage,
              'mensaje',
              invalidMessage,
            ),
          ),
        );
        verifyNever(() => auth.signOut());
      },
    );

    test('si getSession rechaza el refresh, pide iniciar sesión sin invocar la función', () async {
      when(() => auth.getSession()).thenThrow(
        const AuthApiException('dato privado', code: 'refresh_token_not_found'),
      );
      await expectLater(
        search.search('café & música'),
        throwsA(
          isA<SpotifySearchSessionRequired>().having(
            spotifyErrorMessage,
            'mensaje',
            signInMessage,
          ),
        ),
      );
      verifyZeroInteractions(functions);
      verifyNever(() => auth.signOut());
    });

    test(
      'si getSession falla temporalmente, avisa sin invocar la función',
      () async {
        when(() => auth.getSession())
            .thenThrow(AuthRetryableFetchException(message: 'dato privado'));
        await expectLater(
          search.search('café & música'),
          throwsA(
            isA<AuthRetryableFetchException>().having(
              spotifyErrorMessage,
              'mensaje',
              retryMessage,
            ),
          ),
        );
        verifyZeroInteractions(functions);
        verifyNever(() => auth.signOut());
      },
    );

    test('si getSession devuelve null, se detiene antes de invocar', () async {
      when(() => auth.getSession()).thenAnswer((_) async => null);
      await expectLater(
        search.search('café & música'),
        throwsA(isA<SpotifySearchSessionRequired>()),
      );
      verifyZeroInteractions(functions);
    });

    test('503 de Auth en la función muestra un fallo temporal', () async {
      when(invoke).thenThrow(
        const FunctionsHttpException(
          status: 503,
          details: {'code': 'AUTH_UNAVAILABLE'},
        ),
      );
      await expectLater(
        search.search('café & música'),
        throwsA(
          isA<FunctionException>().having(
            spotifyErrorMessage,
            'mensaje',
            retryMessage,
          ),
        ),
      );
    });

    test('espera a que se renueve una sesión antes de invocar', () async {
      final expired = _MockSession();
      when(() => expired.isExpired).thenReturn(true);
      when(() => expired.refreshToken).thenReturn('refresh-de-prueba');
      when(() => auth.currentSession).thenReturn(expired);
      final pending = Completer<Session?>();
      when(() => auth.getSession()).thenAnswer((_) => pending.future);
      when(invoke).thenAnswer(
        (_) async => const FunctionResponse(data: _searchResponse, status: 200),
      );

      final result = search.search('café & música');
      verify(() => auth.getSession()).called(1);
      verifyZeroInteractions(functions);
      pending.complete(_MockSession());
      expect(await result, hasLength(2));
      verify(invoke).called(1);
    });

    testWidgets('la renovación que vence tampoco invoca la función', (
      tester,
    ) async {
      when(() => auth.getSession())
          .thenAnswer((_) => Completer<Session?>().future);
      final result = expectLater(
        search.search('café & música'),
        throwsA(isA<TimeoutException>()),
      );
      await tester.pump(const Duration(seconds: 20));
      await result;
      verifyZeroInteractions(functions);
    });

    test('envía la consulta y lee el resultado neutral', () async {
      when(invoke).thenAnswer(
        (_) async => const FunctionResponse(data: _searchResponse, status: 200),
      );
      final tracks = await search.search('café & música');
      verify(invoke).called(1);
      expect(tracks, hasLength(2));
      expect(tracks.first.title, 'Canción entrañable');
      expect(tracks.first.artist, 'Una, Dos');
      expect(tracks.first.durationMs, 200000);
      expect(tracks.first.uri, uriA);
      expect(
        tracks.first.link.toString(),
        'https://open.spotify.com/track/pruebaA',
      );
      expect(tracks.first.artwork.toString(), 'https://i.scdn.co/image/prueba');
      expect(tracks.first.isrc, 'ISRC123');
      expect(tracks.last.isrc, isNull);
      expect(tracks.last.artwork, isNull);
      expect(tracks.last.durationMs, isNull);
    });

    test('rechaza una respuesta inválida', () async {
      when(
        invoke,
      ).thenAnswer((_) async => const FunctionResponse(data: {}, status: 200));
      await expectLater(search.search('café & música'), throwsFormatException);
    });

    for (final retryAfter in [12, null]) {
      test('distingue cuota y frecuencia con espera: $retryAfter', () async {
        final wait = retryAfter == null ? null : Duration(seconds: retryAfter);
        when(invoke).thenThrow(
          FunctionsHttpException(
            status: 503,
            details: {'code': 'QUOTA_EXCEEDED', 'retryAfter': ?retryAfter},
          ),
        );
        await expectLater(
          search.search('café & música'),
          throwsA(
            isA<SpotifyQuotaExceededException>().having(
              (error) => error.retryAfter,
              'espera',
              wait,
            ),
          ),
        );
        when(invoke).thenThrow(
          FunctionsHttpException(
            status: 429,
            details: {'code': 'RATE_LIMITED', 'retryAfter': ?retryAfter},
          ),
        );
        await expectLater(
          search.search('café & música'),
          throwsA(
            isA<SpotifyRateLimitException>().having(
              (error) => error.retryAfter,
              'espera',
              wait,
            ),
          ),
        );
      });
    }

    test('conserva los fallos de red y los errores generales', () async {
      for (final error in const [
        FunctionsFetchException(),
        FunctionsHttpException(
          status: 502,
          details: {'code': 'UPSTREAM_ERROR'},
        ),
      ]) {
        when(invoke).thenThrow(error);
        await expectLater(search.search('café & música'), throwsA(same(error)));
      }
    });

    testWidgets('vence si la función no responde', (tester) async {
      when(invoke).thenAnswer((_) => Completer<FunctionResponse>().future);
      final result = expectLater(
        search.search('café & música'),
        throwsA(isA<TimeoutException>()),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 20));
      await result;
    });
  });

  test('bloquea nuevas búsquedas durante Retry-After', () async {
    final platform = FakeSpotifyPlatform();
    var now = Duration.zero;
    final search = _MockSearch();
    final session = SpotifyDemoSession(
      clientId: 'id',
      preferences: FakeSpotifyPreferences(),
      search: search,
      platform: platform,
      now: () => now,
    );
    addTearDown(() async {
      session.dispose();
      await platform.close();
    });
    when(() => search.search(any())).thenThrow(
      const SpotifyQuotaExceededException(
        '',
        retryAfter: Duration(seconds: 12),
      ),
    );
    await session.search('café');
    expect(session.searchError, contains('Espera 12 s'));
    expect(
      session.measurementLog,
      contains('QUOTA_EXCEEDED · Retry-After: 12000 ms'),
    );
    expect(platform.authorization, isEmpty);
    await session.search('café');
    now = const Duration(seconds: 11, milliseconds: 999);
    await session.search('café');
    verify(() => search.search('café')).called(1);
    now = const Duration(seconds: 12);
    await session.search('café');
    verify(() => search.search('café')).called(1);
  });
}
