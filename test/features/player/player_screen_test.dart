import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:youtube_player/youtube_player.dart'
    show YoutubePlayer, YoutubePlayerController;
import 'package:youtube_player_platform_interface/youtube_player_platform_interface.dart';
import 'package:yt_jam/app.dart';
import 'package:yt_jam/core/router/app_router.dart';
import 'package:yt_jam/core/supabase/backend_health.dart';
import 'package:yt_jam/features/player/presentation/player_screen.dart';

const _unavailable =
    'El reproductor no está disponible. Revisa la conexión y vuelve a abrir esta pantalla.';

void main() {
  late _FakeYoutubePlatform platform;
  setUp(() {
    platform = _FakeYoutubePlatform();
    YoutubePlayerPlatform.instance = platform;
  });

  testWidgets('carga el vídeo y envía reproducir y pausar al host', (
    tester,
  ) async {
    await _open(tester);
    final first = platform.hosts.single;
    final controller = _controller(tester);
    final nativeView = tester.element(find.byKey(first.viewKey));
    expect(first.params.videoId, 'aqz-KE-bpKQ');
    expect(find.textContaining('Big Buck Bunny'), findsOneWidget);
    first.ready();
    await tester.pumpAndSettle();
    expect(first.calls, isEmpty);

    await _tap(tester, 'Reproducir');
    await _tap(tester, 'Pausar');
    expect(first.calls, [
      ['playVideo'],
      ['pauseVideo'],
    ]);

    await _tap(tester, 'Cargar');
    expect(first.disposeCount, 0);
    expect(platform.hosts.single, same(first));
    expect(_controller(tester), same(controller));
    expect(tester.element(find.byKey(first.viewKey)), same(nativeView));
    expect(first.calls.last, [
      'loadVideoById',
      {'videoId': 'aqz-KE-bpKQ'},
    ]);
  });

  testWidgets('los botones de salto e ir a posición respetan límites', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    host.state(1, videoId: 'aqz-KE-bpKQ');
    host.tick(4.5, 20);
    await tester.pumpAndSettle();
    expect(find.text('Posición: 4,5 s'), findsOneWidget);
    expect(find.text('Duración: 20,0 s'), findsOneWidget);

    await _tap(tester, '+10 s');
    expect(host.calls.last, ['seekTo', 14.5, true]);
    expect(find.text('Posición: 14,5 s'), findsOneWidget);
    await _tap(tester, '+10 s');
    expect(host.calls.last, ['seekTo', 20.0, true]);

    host.tick(4.5, 20);
    await tester.pumpAndSettle();
    await _tap(tester, '-10 s');
    expect(host.calls.last, ['seekTo', 0.0, true]);

    await _enter(tester, 'Segundos', '31');
    await _tap(tester, 'Ir a posición');
    expect(host.calls.last, ['seekTo', 20.0, true]);

    await _enter(tester, 'Segundos', '-1');
    await _tap(tester, 'Ir a posición');
    expect(host.calls.last, ['seekTo', 0.0, true]);

    await _enter(tester, 'Segundos', '12,5');
    await _tap(tester, 'Ir a posición');
    expect(host.calls.last, ['seekTo', 12.5, true]);

    await _enter(tester, 'Segundos', 'NaN');
    await _tap(tester, 'Ir a posición');
    expect(host.calls, hasLength(6));
    expect(
      find.text('Ingresa una posición válida en segundos.'),
      findsOneWidget,
    );
  });

  testWidgets('ignora el tick atrasado al terminar el último vídeo', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _tap(tester, 'Siguiente');
    }
    host.state(1, videoId: 'TLkA0RELQ1g', duration: 654);
    host.tick(9.8, 654);
    await tester.pumpAndSettle();
    expect(find.text('Posición: 9,8 s'), findsOneWidget);

    await _enter(tester, 'Segundos', '9999');
    await _tap(tester, 'Ir a posición');
    expect(host.calls.last, ['seekTo', 654.0, true]);

    host.state(0);
    host.tick(9.8, 654);
    await tester.pumpAndSettle();
    expect(find.text('Estado: Finalizado'), findsOneWidget);
    expect(find.text('Posición: 654,0 s'), findsOneWidget);
    expect(host.calls, hasLength(4));

    await _tap(tester, '-10 s');
    expect(host.calls.last, ['seekTo', 644.0, true]);

    host.state(1);
    host.tick(646.2, 654);
    await tester.pumpAndSettle();
    expect(find.text('Estado: Reproduciendo'), findsOneWidget);
    expect(find.text('Posición: 646,2 s'), findsOneWidget);
  });

  testWidgets('espera al tick tras un seek sin duración conocida', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    host.state(1, videoId: 'aqz-KE-bpKQ');
    host.tick(9.8, 0);
    await tester.pumpAndSettle();
    expect(find.text('Duración: —'), findsOneWidget);

    await _enter(tester, 'Segundos', '37');
    await _tap(tester, 'Ir a posición');
    expect(host.calls.single, ['seekTo', 37.0, true]);
    expect(find.text('Posición: 9,8 s'), findsOneWidget);

    host.tick(37, 0);
    await tester.pumpAndSettle();
    expect(find.text('Posición: 37,0 s'), findsOneWidget);
  });

  testWidgets('carga en el segundo indicado y valida los segundos', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    final controller = _controller(tester);
    host.ready();
    host.state(1, videoId: 'aqz-KE-bpKQ');
    host.tick(15, 20);
    host.emit('error', 5);
    host.emit('autoplayBlocked');
    await tester.pumpAndSettle();
    final oldError = find.text(
      'El reproductor HTML5 no puede reproducir este vídeo.',
    );
    final autoplay = find.text(
      'Reproducción automática bloqueada. Pulsa Reproducir.',
    );
    expect(oldError, findsOneWidget);
    expect(autoplay, findsOneWidget);

    await _enter(tester, 'Segundos', '-3');
    await _tap(tester, 'Cargar desde el segundo');
    expect(host.calls, isEmpty);
    expect(
      find.text('Ingresa un segundo inicial mayor o igual a cero.'),
      findsOneWidget,
    );

    await _enter(tester, 'Segundos', '42');
    await _tap(tester, 'Cargar desde el segundo');
    host.tick(18, 20);
    host.state(0);
    await tester.pumpAndSettle();
    expect(oldError, findsNothing);
    expect(autoplay, findsNothing);
    expect(find.text('Posición: 0,0 s'), findsOneWidget);
    expect(find.text('Duración: —'), findsOneWidget);
    expect(host.calls.single, [
      'loadVideoById',
      {'videoId': 'aqz-KE-bpKQ', 'startSeconds': 42.0},
    ]);

    await _enter(tester, 'Segundos', '12,5');
    await _tap(tester, 'Cargar desde el segundo');
    expect(host.calls.last, [
      'loadVideoById',
      {'videoId': 'aqz-KE-bpKQ', 'startSeconds': 12.5},
    ]);
    expect(platform.hosts.single, same(host));
    expect(_controller(tester), same(controller));
  });

  testWidgets('siguiente y ended avanzan sin duplicados ni reinicio', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    final controller = _controller(tester);
    host.ready();
    host.state(1, videoId: 'aqz-KE-bpKQ');
    await tester.pumpAndSettle();
    await _tap(tester, 'Siguiente');

    host.state(0);
    host.state(1, videoId: 'aqz-KE-bpKQ');
    host.state(0);
    await tester.pumpAndSettle();
    expect(find.text('Estado: Sin iniciar'), findsOneWidget);

    host.state(5, videoId: 'eRsGyueVLvQ');
    host.state(0);
    await tester.pumpAndSettle();
    expect(find.text('Estado: Finalizado'), findsOneWidget);
    expect(host.calls.single, [
      'loadVideoById',
      {'videoId': 'eRsGyueVLvQ'},
    ]);

    host.state(1);
    host.state(0);
    host.state(0);
    host.emit('rate', 2);
    await tester.pumpAndSettle();
    expect(host.calls, hasLength(2));
    expect(host.calls.last, [
      'loadVideoById',
      {'videoId': 'R6MlUcmOul8'},
    ]);

    host.state(1, videoId: 'R6MlUcmOul8');
    host.state(0);
    await tester.pumpAndSettle();
    expect(host.calls, hasLength(3));
    expect(host.calls.last, [
      'loadVideoById',
      {'videoId': 'TLkA0RELQ1g'},
    ]);
    host.state(1, videoId: 'TLkA0RELQ1g');
    host.state(0);
    host.state(0);
    await tester.pumpAndSettle();

    expect(platform.hosts.single, same(host));
    expect(_controller(tester), same(controller));
    expect(host.calls, hasLength(3));
    expect(find.text('Estado: Finalizado'), findsOneWidget);
    expect(find.textContaining('Elephants Dream'), findsOneWidget);
    expect(host.disposeCount, 0);
    final next = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Siguiente'),
    );
    expect(next.onPressed, isNull);
  });

  testWidgets(
    'ignora el fin anterior al recargar el mismo ID sin metadatos nuevos',
    (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      host.ready();
      host.state(1, videoId: 'aqz-KE-bpKQ');
      await tester.pumpAndSettle();

      await _tap(tester, 'Cargar');
      host.state(5);
      host.state(0);
      await tester.pumpAndSettle();
      expect(host.calls.single, [
        'loadVideoById',
        {'videoId': 'aqz-KE-bpKQ'},
      ]);
      expect(find.text('Estado: Finalizado'), findsOneWidget);

      host.state(1);
      host.state(0);
      await tester.pumpAndSettle();
      expect(host.calls, hasLength(2));
      expect(host.calls.last, [
        'loadVideoById',
        {'videoId': 'eRsGyueVLvQ'},
      ]);
      expect(platform.hosts.single, same(host));
    },
  );

  testWidgets(
    'el auto-siguiente conserva el teclado y una carga manual lo cierra',
    (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      host.ready();
      host.state(1, videoId: 'aqz-KE-bpKQ');
      await tester.pumpAndSettle();
      await _enter(tester, 'Segundos', '12');
      expect(tester.testTextInput.isVisible, isTrue);

      host.state(0);
      await tester.pumpAndSettle();
      expect(host.calls.single, [
        'loadVideoById',
        {'videoId': 'eRsGyueVLvQ'},
      ]);
      expect(tester.testTextInput.isVisible, isTrue);

      await _tap(tester, 'Cargar');
      expect(host.calls, hasLength(2));
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  for (final (label, field, input, videoId) in [
    ('Cargar ID', 'ID de vídeo', 'TLkA0RELQ1g', 'TLkA0RELQ1g'),
    ('Siguiente', 'Segundos', '12', 'eRsGyueVLvQ'),
  ]) {
    testWidgets('$label cierra el teclado y carga el vídeo', (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      host.ready();
      await tester.pumpAndSettle();
      await _enter(tester, field, input);
      expect(tester.testTextInput.isVisible, isTrue);

      await _tap(tester, label);
      expect(host.calls.single, [
        'loadVideoById',
        {'videoId': videoId},
      ]);
      expect(tester.testTextInput.isVisible, isFalse);
    });
  }

  testWidgets(
    'descarta los metadatos anteriores hasta recibir el vídeo pedido',
    (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      host.ready();
      host.state(
        1,
        videoId: 'aqz-KE-bpKQ',
        title: 'Título anterior',
        duration: 20,
      );
      await tester.pumpAndSettle();
      expect(find.text('Duración: 20,0 s'), findsOneWidget);

      await _tap(tester, 'Siguiente');
      expect(host.calls.single, [
        'loadVideoById',
        {'videoId': 'eRsGyueVLvQ'},
      ]);
      host.state(
        -1,
        videoId: 'aqz-KE-bpKQ',
        title: 'Título anterior',
        duration: 20,
      );
      host.state(3);
      host.state(-1);
      await tester.pumpAndSettle();
      expect(find.textContaining('Título anterior'), findsNothing);
      expect(find.text('Duración: —'), findsOneWidget);

      host.state(
        1,
        videoId: 'eRsGyueVLvQ',
        title: 'Sintel de Blender',
        duration: 90.5,
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Vídeo actual: Sintel de Blender (eRsGyueVLvQ)'),
        findsOneWidget,
      );
      expect(find.text('Estado: Reproduciendo'), findsOneWidget);
      expect(find.text('Posición: 0,0 s'), findsOneWidget);
      expect(find.text('Duración: 90,5 s'), findsOneWidget);
    },
  );

  testWidgets('refleja el vídeo relacionado abierto desde el reproductor', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    host.state(
      1,
      videoId: 'aqz-KE-bpKQ',
      title: 'Big Buck Bunny',
      duration: 90,
    );
    host.tick(45, 90);
    await tester.pumpAndSettle();
    expect(find.text('Posición: 45,0 s'), findsOneWidget);

    host.state(
      -1,
      videoId: 'TLkA0RELQ1g',
      title: 'Elephants Dream',
      duration: 120,
    );
    host.state(1);
    await tester.pumpAndSettle();
    expect(
      find.text('Vídeo actual: Elephants Dream (TLkA0RELQ1g)'),
      findsOneWidget,
    );
    expect(find.text('Posición: 0,0 s'), findsOneWidget);
    expect(find.text('Duración: 120,0 s'), findsOneWidget);

    host.state(0);
    await tester.pumpAndSettle();
    expect(find.text('Estado: Finalizado'), findsOneWidget);
    expect(host.calls, isEmpty);
    await _tap(tester, 'Siguiente');
    expect(host.calls.single, [
      'loadVideoById',
      {'videoId': 'eRsGyueVLvQ'},
    ]);
  });

  testWidgets('limpia el error de reproducción cuando confirma playing', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    host.state(5, videoId: 'aqz-KE-bpKQ');
    host.emit('error', 5);
    await tester.pumpAndSettle();
    final error = find.text(
      'El reproductor HTML5 no puede reproducir este vídeo.',
    );
    expect(error, findsOneWidget);

    await _tap(tester, 'Reproducir');
    expect(host.calls.single, ['playVideo']);
    expect(error, findsOneWidget);
    host.state(1);
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(find.text('Estado: Reproduciendo'), findsOneWidget);
  });

  testWidgets('muestra los estados, el bloqueo de autoplay y su recuperación', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    host.ready();
    for (final (code, label) in [
      (-1, 'Sin iniciar'),
      (5, 'Preparado'),
      (3, 'Cargando datos'),
      (1, 'Reproduciendo'),
      (2, 'En pausa'),
    ]) {
      host.state(code, videoId: code == -1 ? 'aqz-KE-bpKQ' : null);
      await tester.pumpAndSettle();
      expect(find.text('Estado: $label'), findsOneWidget);
    }
    host.emit('autoplayBlocked');
    await tester.pumpAndSettle();
    final message = find.text(
      'Reproducción automática bloqueada. Pulsa Reproducir.',
    );
    expect(message, findsOneWidget);
    await _tap(tester, 'Reproducir');
    expect(host.calls.last, ['playVideo']);
    host.state(1);
    await tester.pumpAndSettle();
    expect(message, findsNothing);
  });

  testWidgets(
    'valida ID manual y permite continuar tras el error de un ID inexistente',
    (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      host.ready();
      await tester.pumpAndSettle();
      await _enter(tester, 'ID de vídeo', 'no válido');
      await _tap(tester, 'Cargar ID');
      expect(host.calls, isEmpty);
      expect(find.text('Ingresa un ID de 11 caracteres.'), findsOneWidget);

      await _enter(tester, 'ID de vídeo', ' AAAAAAAAAAA ');
      await _tap(tester, 'Cargar ID');
      expect(host.calls.single, [
        'loadVideoById',
        {'videoId': 'AAAAAAAAAAA'},
      ]);
      host.emit('error', 150);
      await tester.pumpAndSettle();
      final error = find.text(
        'Este vídeo no está disponible o YouTube no permite insertarlo.',
      );
      expect(error, findsOneWidget);

      await _tap(tester, 'Cargar');
      expect(error, findsNothing);
      host.emit('error', 150);
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);

      await _tap(tester, 'Siguiente');
      expect(platform.hosts.single, same(host));
      expect(host.calls.last, [
        'loadVideoById',
        {'videoId': 'aqz-KE-bpKQ'},
      ]);
      expect(error, findsNothing);
    },
  );

  testWidgets(
    'muestra un fallo al crear el host y permite volver a la pantalla',
    (tester) async {
      platform.failNextHost = true;
      await _open(tester);
      expect(find.byType(YoutubePlayer), findsNothing);
      final error = find.text(_unavailable);
      expect(error, findsOneWidget);
      final load = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Cargar'),
      );
      expect(load.onPressed, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _open(tester);
      expect(find.byType(YoutubePlayer), findsOneWidget);
      expect(platform.hosts, hasLength(1));
      expect(error, findsNothing);
    },
  );

  testWidgets('mantiene el fallo de carga si ready llega después del error', (
    tester,
  ) async {
    await _open(tester);
    final host = platform.hosts.single;
    final error = find.text(_unavailable);
    expect(error, findsNothing);

    host.emit('loadError', 'falló la carga de la página');
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);

    host.ready();
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    expect(find.text('Estado: Sin iniciar'), findsOneWidget);
    final load = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Cargar'),
    );
    expect(load.onPressed, isNull);
  });

  testWidgets(
    'la pérdida del render deshabilita todas las órdenes y mantiene el error',
    (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      final controller = _controller(tester);
      host.ready();
      host.state(1, videoId: 'aqz-KE-bpKQ');
      await tester.pumpAndSettle();
      expect(find.text('Estado: Reproduciendo'), findsOneWidget);
      await _tap(tester, 'Reproducir');
      expect(host.calls.single, ['playVideo']);

      host.loseRenderer();
      host.ready();
      host.state(1);
      host.state(0);
      await tester.pumpAndSettle();
      final error = find.text(_unavailable);
      expect(error, findsOneWidget);
      expect(find.text('Estado: Sin iniciar'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Cargar'))
            .onPressed,
        isNull,
      );
      for (final label in [
        'Reproducir',
        'Pausar',
        '-10 s',
        '+10 s',
        'Siguiente',
        'Ir a posición',
        'Cargar desde el segundo',
        'Cargar ID',
      ]) {
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, label),
              )
              .onPressed,
          isNull,
          reason: label,
        );
      }

      expect(host.disposeCount, 0);
      expect(platform.hosts.single, same(host));
      expect(_controller(tester), same(controller));
    },
  );

  testWidgets('permite cerrar mientras falla el inicio del host', (
    tester,
  ) async {
    final pending = Completer<void>();
    platform.hostGate = pending.future;
    platform.failNextHost = true;
    await _open(tester);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    pending.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cierra antes de recibir el host sin una excepción _Closed', (
    tester,
  ) async {
    final pending = Completer<void>();
    platform.hostGate = pending.future;
    await _open(tester);
    expect(find.byType(YoutubePlayer), findsNothing);
    final host = platform.hosts.single;

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    pending.complete();
    await tester.pumpAndSettle();
    expect(host.disposeCount, 1);
    expect(tester.takeException(), isNull);
  });

  for (final ready in [false, true]) {
    testWidgets('cierra el host una vez con isReady=$ready', (tester) async {
      await _open(tester);
      final host = platform.hosts.single;
      expect(find.byType(YoutubePlayer), findsOneWidget);
      if (ready) host.ready();
      await tester.pumpAndSettle();

      final controller = tester
          .widget<YoutubePlayer>(find.byType(YoutubePlayer))
          .controller;
      expect(controller.value.isReady, ready);
      expect(host.eventListeners, 2);
      final streamClosed = controller.stream.drain<void>();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await streamClosed;

      expect(host.disposeCount, 1);
      expect(host.eventListenersAtDispose, 0);
      expect(platform.hosts, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [
    Size(320, 640),
    Size(640, 280),
    Size(180, 640),
    Size(640, 180),
  ]) {
    testWidgets('mantiene el mínimo y los controles nativos en $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester);

      final host = platform.hosts.single;
      final player = tester.widget<YoutubePlayer>(find.byType(YoutubePlayer));
      final rect = tester.getRect(find.byKey(host.viewKey));
      final loadButton = tester.getRect(
        find.widgetWithText(FilledButton, 'Cargar'),
      );
      expect(rect.width, greaterThanOrEqualTo(200));
      expect(rect.height, greaterThanOrEqualTo(200));
      expect(loadButton.top, greaterThanOrEqualTo(rect.bottom));
      expect(player.controlsBuilder, isNull);
      expect(host.params.playerVars['controls'], 1);
      expect(host.params.playerVars['fs'], 1);
      expect(host.params.playerVars['hl'], 'es');
      expect(host.params.playerVars['cc_lang_pref'], 'en');
      expect(host.params.playerVars['cc_load_policy'], 1);
      expect(host.params.hiddenElements, isEmpty);
      expect(host.params.interceptButtons, isFalse);
    });
  }

  testWidgets(
    'la ruta y el enlace de inicio están disponibles en debug desde Pruebas',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendHealthProvider.overrideWith(
              (ref) async => DateTime.utc(2026),
            ),
          ],
          child: const MusicJamApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = GoRouter.of(tester.element(find.text('Music Jam')));
      expect(Routes.devPlayer, '/dev/player');
      expect(
        router.configuration.routes.whereType<GoRoute>().any(
          (route) => route.path == Routes.devPlayer,
        ),
        kDebugMode,
      );
      final link = find.text('Prueba del reproductor');
      expect(link, findsNothing);
      if (kDebugMode) {
        await _tap(tester, 'Pruebas de desarrollo');
        await _tap(tester, 'Prueba del reproductor');
        expect(router.state.uri.path, '/dev/player');
        expect(find.byType(PlayerScreen), findsOneWidget);
        final host = platform.hosts.single;
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(PlayerScreen), findsNothing);
        expect(host.disposeCount, 1);
        expect(link, findsOneWidget);
      }
    },
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: PlayerScreen()));
  await tester.pumpAndSettle();
}

YoutubePlayerController _controller(WidgetTester tester) =>
    tester.widget<YoutubePlayer>(find.byType(YoutubePlayer)).controller;

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextField, label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

class _FakeYoutubePlatform extends YoutubePlayerPlatform {
  final hosts = <_FakeYoutubeHost>[];
  Future<void>? hostGate;
  bool failNextHost = false;

  @override
  Future<YoutubePlayerHost> createHost(YoutubeHostParams params) async {
    if (failNextHost) {
      failNextHost = false;
      await hostGate;
      throw StateError('falló la creación del host');
    }
    final host = _FakeYoutubeHost(params);
    hosts.add(host);
    await hostGate;
    return host;
  }
}

final class _FakeYoutubeHost extends BridgeHost {
  _FakeYoutubeHost(this.params);

  final YoutubeHostParams params;
  final viewKey = UniqueKey();
  final calls = <List<Object?>>[];
  int disposeCount = 0;
  int eventListeners = 0;
  int? eventListenersAtDispose;
  bool _rendererGone = false;

  @override
  Stream<PlayerEvent> get events => Stream.multi((sink) {
    eventListeners++;
    final subscription = super.events.listen(
      sink.addSync,
      onError: sink.addErrorSync,
      onDone: sink.closeSync,
    );
    sink.onCancel = () {
      eventListeners--;
      return subscription.cancel();
    };
  }, isBroadcast: true);

  @override
  bool get supportsElementControl => true;

  @override
  Widget buildView({
    Set<Factory<OneSequenceGestureRecognizer>> gestureRecognizers = const {},
  }) => SizedBox.expand(key: viewKey);

  @override
  void exitFullscreen() {}

  @override
  void setBackgroundColor(Color color) {}

  @override
  void sendToPage(String json) {
    if (_rendererGone) return;
    final call = jsonDecode(json) as Map<String, Object?>;
    final args = call['a'] as List<Object?>;
    calls.add([call['m'], ...args]);
  }

  @override
  void disposeNative() {
    eventListenersAtDispose = eventListeners;
    disposeCount++;
  }

  void emit(String event, [Object? data]) =>
      receiveFromPage(jsonEncode({'e': event, 'd': data}));

  void ready() => emit('ready');

  void loseRenderer() {
    _rendererGone = true;
    emit('loadError', 'WebView renderer gone (crashed=true)');
  }

  void state(int code, {String? videoId, String? title, double? duration}) =>
      emit('state', {
        's': code,
        if (videoId != null) 'v': {'id': videoId, 't': ?title},
        'du': ?duration,
      });

  void tick(double position, double duration) =>
      emit('tick', [position, 0, duration, 100, 0]);
}
