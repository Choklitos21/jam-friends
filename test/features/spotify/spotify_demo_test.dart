import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spotify_sdk/spotify_sdk.dart';
import 'package:yt_jam/features/spotify/data/spotify_web_search.dart';
import 'package:yt_jam/features/spotify/domain/spotify_demo.dart';
import 'package:yt_jam/features/spotify/presentation/spotify_demo_session.dart';

import 'spotify_fake.dart';

class _MockSearch extends Mock implements SpotifySearch {}

const _searchResponse = {
  'tracks': {
    'items': [
      {
        'uri': uriA,
        'name': 'Canción entrañable',
        'artists': [
          {'name': 'Una'},
          {'name': 'Dos'},
        ],
        'duration_ms': 200000,
        'external_ids': {'isrc': 'ISRC123'},
        'album': {
          'images': [
            {'url': 'https://i.scdn.co/image/prueba'},
          ],
        },
      },
      null,
      {
        'uri': uriB,
        'name': 'Otra',
        'artists': [
          {'name': 'Tres'},
        ],
        'duration_ms': 1000,
      },
    ],
  },
};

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

  for (final premium in [true, false]) {
    test('clasifica 403 con requisito Premium: $premium', () async {
      final webSearch = SpotifyWebSearch(
        MockClient(
          (_) async => http.Response(
            premium
                ? '{"error":{"reason":"PREMIUM_REQUIRED"}}'
                : '{"error":{"status":403}}',
            403,
          ),
        ),
      );
      await expectLater(
        webSearch.search('café', 'token-falso'),
        throwsA(
          isA<SpotifySearchHttpError>()
              .having((error) => error.status, 'status', 403)
              .having(
                (error) => error.error,
                'error de Spotify',
                premium
                    ? isA<SpotifyPremiumRequiredException>()
                    : isA<SpotifyAuthenticationException>().having(
                        (error) => error.code,
                        'code',
                        'HTTP_403',
                      ),
              ),
        ),
      );
    });
  }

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

    test('autoriza en primer plano antes de App Remote y comparte el token vigente', () async {
      await session.connect();
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
      ]);
      when(() => search.search('café', 'token-falso'))
          .thenAnswer((_) async => []);
      await session.search('café');
      expect(platform.tokenRequests, 1);
      expect(preferences.state.writes, [
        ('spotify_app_remote_authorized', true),
      ]);
      verify(() => search.search('café', 'token-falso')).called(1);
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

    test('Desconectar conserva la marca y el token vigente para reconectar y buscar', () async {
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
      when(() => search.search('café', 'token-falso'))
          .thenAnswer((_) async => []);
      await session.search('café');
      expect(platform.tokenRequests, 1);
      verify(() => search.search('café', 'token-falso')).called(1);
    });

    test('conectar y buscar comparten una autorización pendiente', () async {
      final pending = platform.tokenResponse = Completer<String>();
      when(() => search.search('café', 'token-falso'))
          .thenAnswer((_) async => []);
      final connecting = session.connect();
      await Future<void>.delayed(Duration.zero);
      final searching = session.search('café');
      await Future<void>.delayed(Duration.zero);
      expect(platform.tokenRequests, 1);
      expect(platform.authorization, [('token', 'app-remote-control')]);
      verifyNever(() => search.search(any(), any()));

      pending.complete('token-falso');
      await Future.wait([connecting, searching]);
      expect(platform.tokenRequests, 1);
      expect(platform.authorization, [
        ('token', 'app-remote-control'),
        'conectar',
      ]);
      verify(() => search.search('café', 'token-falso')).called(1);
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

    for (final close in [false, true]) {
      test(
        'ignora la búsqueda tardía tras ${close ? 'salir' : 'desconectar'}',
        () async {
          await session.connect();
          final response = Completer<List<SpotifyDemoTrack>>();
          when(() => search.search(any(), any()))
              .thenAnswer((_) => response.future);
          final searching = session.search('café');
          await Future<void>.delayed(Duration.zero);
          if (close) {
            session.dispose();
          } else {
            await session.disconnect();
          }
          response.complete(parseSpotifySearch(_searchResponse));
          await searching;
          expect(session.results, isNull);
          expect(session.measurementLog, contains('Se solicitó un token'));
          expect(session.measurementLog, isNot(contains('token-falso')));
          expect(session.measurementLog, isNot(contains('id-privado')));
          if (close) {
            session = SpotifyDemoSession(
              clientId: '',
              preferences: preferences,
              search: search,
              platform: platform,
            );
          }
        },
      );
    }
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

  test(
    'realiza una búsqueda HTTPS y lee artista, duración, URI e ISRC opcional',
    () async {
      final search = SpotifyWebSearch(
        MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.scheme, 'https');
          expect(request.url.host, 'api.spotify.com');
          expect(request.url.path, '/v1/search');
          expect(request.url.queryParameters, {
            'q': 'café & música',
            'type': 'track',
            'limit': '10',
          });
          expect(request.headers['authorization'], 'Bearer token-falso');
          expect(request.followRedirects, isFalse);
          return http.Response.bytes(
            utf8.encode(jsonEncode(_searchResponse)),
            200,
          );
        }),
      );
      final tracks = await search.search('café & música', 'token-falso');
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
      expect(() => parseSpotifySearch({}), throwsFormatException);
    },
  );

  for (final quota in [true, false]) {
    test(
      'distingue 429 ${quota ? 'por cuota' : 'por frecuencia'} y lee Retry-After',
      () async {
        final search = SpotifyWebSearch(
          MockClient(
            (_) async => http.Response(
              quota
                  ? '{"error":{"reason":"QUOTA_EXCEEDED"}}'
                  : '{"error":{"status":429}}',
              429,
              headers: {'Retry-After': '12'},
            ),
          ),
        );
        final exception = quota
            ? isA<SpotifyQuotaExceededException>()
            : isA<SpotifyRateLimitException>();
        await expectLater(
          search.search('prueba', 'token-falso'),
          throwsA(
            isA<SpotifySearchHttpError>()
                .having((error) => error.status, 'status', 429)
                .having(
                  (error) => error.error,
                  'error de Spotify',
                  exception.having(
                    (e) => e.retryAfter,
                    'espera',
                    const Duration(seconds: 12),
                  ),
                ),
          ),
        );
      },
    );
  }

  test(
    'vuelve a pedir el token una vez tras 401 y reutiliza el nuevo',
    () async {
      final platform = FakeSpotifyPlatform();
      final search = _MockSearch();
      final session = SpotifyDemoSession(
        clientId: 'id',
        preferences: FakeSpotifyPreferences(),
        search: search,
        platform: platform,
      );
      addTearDown(() async {
        session.dispose();
        await platform.close();
      });
      when(() => search.search('café', 'token-falso'))
          .thenThrow(const SpotifySearchUnauthorized());
      when(() => search.search('café', 'token-falso-renovado'))
          .thenAnswer((_) async => parseSpotifySearch(_searchResponse));

      await session.search('café');
      await session.search('café');
      expect(platform.tokenRequests, 2);
      expect(session.results?.first.uri, uriA);
      verify(() => search.search('café', 'token-falso')).called(1);
      verify(() => search.search('café', 'token-falso-renovado')).called(2);
    },
  );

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
    when(() => search.search(any(), any())).thenThrow(
      const SpotifyQuotaExceededException(
        '',
        retryAfter: Duration(seconds: 12),
      ),
    );
    await session.search('café');
    expect(session.searchError, contains('Espera 12 s'));
    expect(
      session.measurementLog,
      contains('HTTP 429 · QUOTA_EXCEEDED · Retry-After: 12000 ms'),
    );
    expect(session.measurementLog, isNot(contains('token-falso')));
    await session.search('café');
    now = const Duration(seconds: 11, milliseconds: 999);
    await session.search('café');
    verify(() => search.search('café', 'token-falso')).called(1);
    now = const Duration(seconds: 12);
    await session.search('café');
    verify(() => search.search('café', 'token-falso')).called(1);
  });

  test('solicita otro token después de una hora', () async {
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
    when(() => search.search(any(), any())).thenAnswer((_) async => []);
    await session.search('café');
    now = const Duration(minutes: 59);
    await session.search('música');
    now = const Duration(hours: 1);
    await session.search('otra');
    verify(() => search.search('café', 'token-falso')).called(1);
    verify(() => search.search('música', 'token-falso')).called(1);
    verify(() => search.search('otra', 'token-falso-renovado')).called(1);
  });
}
