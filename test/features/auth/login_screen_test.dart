import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yt_jam/core/router/app_router.dart';
import 'package:yt_jam/features/auth/presentation/listening_together.dart';
import 'package:yt_jam/features/auth/presentation/login_screen.dart';

import '../../widget_test.dart' show buildApp;

const _error =
    'No se pudo entrar. Revisa tu conexión y vuelve a pulsar Continuar con Google.';

void main() {
  setUpAll(() async {
    final fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(
        File('$fonts/Roboto-$weight.ttf')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
    }
    await roboto.load();
  });

  Future<void> pump(
    WidgetTester tester,
    LoginScreen screen, {
    Size size = const Size(412, 915),
    double textScale = 1,
    bool reduceMotion = true,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
              padding: padding,
            ),
            child: screen,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('estado normal: permite continuar y avisa de Spotify Premium', (
    tester,
  ) async {
    var calls = 0;
    await pump(tester, LoginScreen(onContinue: () => calls++));
    expect(find.textContaining('Spotify Premium'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byTooltip('Volver al inicio'), findsNothing);
    await tester.tap(find.text('Continuar con Google'));
    expect(calls, 1);
  });

  testWidgets('un doble toque antes de actualizar el estado entra una vez', (
    tester,
  ) async {
    var calls = 0;
    var loading = false;
    await pump(tester, LoginScreen(onContinue: () => calls++));
    await tester.tap(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    expect(calls, 1);

    calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => LoginScreen(
            loading: loading,
            onContinue: () => setState(() {
              calls++;
              loading = true;
            }),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    for (var tap = 0; tap < 3; tap++) {
      await tester.tap(find.byType(FilledButton));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(calls, 1);
  });

  testWidgets('cargando: informa, bloquea el botón y oculta el error', (
    tester,
  ) async {
    var calls = 0;
    await pump(
      tester,
      LoginScreen(
        onContinue: () => calls++,
        loading: true,
        errorMessage: _error,
      ),
    );
    expect(find.text('Entrando con Google…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(_error), findsNothing);
    await tester.tap(find.byType(FilledButton));
    expect(calls, 0);
  });

  testWidgets('error: lo anuncia y permite reintentar', (tester) async {
    final semantics = tester.ensureSemantics();
    var calls = 0;
    await pump(
      tester,
      LoginScreen(onContinue: () => calls++, errorMessage: _error),
    );
    expect(
      tester.getSemantics(find.text(_error)),
      isSemantics(isLiveRegion: true),
    );
    await tester.tap(find.text('Continuar con Google'));
    await tester.pump();
    await tester.tap(find.text('Continuar con Google'));
    expect(calls, 2);
    semantics.dispose();
  });

  testWidgets('sin autenticación configurada el botón lo indica', (
    tester,
  ) async {
    await pump(tester, const LoginScreen());
    expect(find.text('Acceso con Google aún no disponible'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
      false,
    );
  });

  testWidgets('la animación termina sola y se omite al reducir movimiento', (
    tester,
  ) async {
    await pump(tester, const LoginScreen(), reduceMotion: false);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const LoginScreen());
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('cargando se anuncia al lector de pantalla', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, LoginScreen(onContinue: () {}));
    expect(
      tester.getSemantics(find.text('Continuar con Google')),
      isSemantics(isLiveRegion: false),
    );
    await pump(tester, LoginScreen(onContinue: () {}, loading: true));
    expect(
      tester.getSemantics(find.text('Entrando con Google…')),
      isSemantics(isLiveRegion: true, isEnabled: false, isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('el indicador de carga no repinta la carátula', (tester) async {
    await pump(tester, LoginScreen(onContinue: () {}, loading: true));
    final artwork = tester.renderObject(
      find.descendant(
        of: find.byType(SyncArtwork),
        matching: find.byType(CustomPaint),
      ),
    );
    final spinner = tester.renderObject(find.byType(CircularProgressIndicator));
    final painted = <RenderObject>[];
    debugOnProfilePaint = painted.add;
    addTearDown(() => debugOnProfilePaint = null);
    await tester.pump(const Duration(milliseconds: 100));
    debugOnProfilePaint = null;
    expect(painted, contains(spinner));
    expect(painted, isNot(contains(artwork)));
  });

  testWidgets(
    'reducir movimiento muestra la ilustración en su posición final',
    (tester) async {
      List<Offset> listeners() => [
        for (final initial in ['A', 'L', 'S', 'M'])
          tester.getCenter(find.text(initial)),
      ];
      double sync() =>
          tester.widget<SyncArtwork>(find.byType(SyncArtwork)).sync.value;

      await pump(tester, const LoginScreen(), reduceMotion: false);
      final start = listeners();
      expect(sync(), 0);
      await tester.pumpAndSettle();
      final end = listeners();
      expect(end, isNot(start));

      await tester.pumpWidget(const SizedBox());
      await pump(tester, const LoginScreen());
      expect(listeners(), end);
      expect(sync(), 1);
    },
  );

  for (final loading in [true, false]) {
    testWidgets('el botón deshabilitado cumple AA con carga: $loading', (
      tester,
    ) async {
      await pump(tester, LoginScreen(loading: loading));
      final button = find.byType(FilledButton);
      final fill = tester
          .widget<Material>(
            find.descendant(of: button, matching: find.byType(Material)),
          )
          .color!;
      final label = tester
          .widget<RichText>(
            find.descendant(of: button, matching: find.byType(RichText)),
          )
          .text
          .style!
          .color!;
      expect(tester.widget<FilledButton>(button).enabled, isFalse);
      expect((fill.a, label.a), (1, 1));
      final luminances = [fill.computeLuminance(), label.computeLuminance()]
        ..sort();
      expect(
        (luminances.last + 0.05) / (luminances.first + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  for (final (size, scale, padding) in const [
    (Size(690, 296), 2.0, EdgeInsets.zero),
    (Size(690, 296), 3.0, EdgeInsets.zero),
    (Size(690, 240), 2.0, EdgeInsets.zero),
    (Size(690, 160), 1.0, EdgeInsets.zero),
    (Size(690, 60), 2.0, EdgeInsets.zero),
    (Size(412, 200), 2.0, EdgeInsets.zero),
    (Size(915, 412), 2.0, EdgeInsets.fromLTRB(48, 24, 48, 24)),
    (Size(412, 915), 1.0, EdgeInsets.fromLTRB(0, 48, 0, 24)),
  ]) {
    testWidgets('$size con texto x$scale y márgenes $padding no desborda', (
      tester,
    ) async {
      await pump(
        tester,
        LoginScreen(onContinue: () {}, onExit: () {}),
        size: size,
        textScale: scale,
        padding: padding,
      );
      expect(tester.takeException(), isNull);
      final artwork = tester.getSize(find.byType(SyncArtwork));
      expect(artwork.width, artwork.height);
      expect(artwork.width, greaterThan(64));
      if (scale <= 2) {
        expect(
          tester.getSize(find.text('Music Jam')).height,
          closeTo(22 * scale, 0.5),
        );
      }
      final button = find.byType(FilledButton);
      await tester.ensureVisible(button);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(button).dy, greaterThanOrEqualTo(padding.top));
      expect(
        tester.getBottomLeft(button).dy,
        lessThanOrEqualTo(size.height - padding.bottom),
      );
    });
  }

  const states = {
    'normal': (loading: false, error: null, available: true),
    'cargando': (loading: true, error: null, available: true),
    'error': (loading: false, error: _error, available: true),
    'no disponible': (loading: false, error: null, available: false),
  };
  for (final MapEntry(key: name, value: state) in states.entries) {
    LoginScreen screen() => LoginScreen(
      onContinue: state.available ? () {} : null,
      loading: state.loading,
      errorMessage: state.error,
      onExit: () {},
    );

    for (final size in const [
      Size(360, 640),
      Size(412, 915),
      Size(640, 360),
      Size(915, 412),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name cabe en $size con texto x$scale', (tester) async {
          await pump(tester, screen(), size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          final button = find.byType(FilledButton);
          final notice = find.textContaining('Spotify Premium');
          if (scale == 1) {
            final scroll = tester.state<ScrollableState>(
              find.byType(Scrollable),
            );
            expect(scroll.position.maxScrollExtent, 0);
          }
          for (final target in [button, notice]) {
            if (scale > 1) {
              await tester.ensureVisible(target);
              await tester.pump();
            }
            expect(tester.getTopLeft(target).dy, greaterThanOrEqualTo(0));
            expect(
              tester.getBottomLeft(target).dy,
              lessThanOrEqualTo(size.height),
            );
          }
        });
      }
    }

    testWidgets('$name cumple contraste, zonas táctiles y etiquetas', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, screen());
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }

  testWidgets('el título cabe en una línea en el teléfono más estrecho', (
    tester,
  ) async {
    await pump(tester, const LoginScreen(), size: const Size(360, 640));
    expect(tester.getSize(find.text('La misma canción, a la vez')).height, 32);
  });

  testWidgets('la G de Google solo aparece en el botón disponible', (
    tester,
  ) async {
    final logo = find.descendant(
      of: find.byType(FilledButton),
      matching: find.byType(Image),
    );
    await pump(tester, LoginScreen(onContinue: () {}));
    await tester.runAsync(
      () =>
          precacheImage(tester.widget<Image>(logo).image, tester.element(logo)),
    );
    await tester.pump();
    expect(tester.getSize(logo), const Size.square(20));
    final button = tester.getRect(find.byType(FilledButton));
    expect(tester.getRect(logo).left - button.left, 12);
    final raw = tester.widget<RawImage>(
      find.descendant(of: logo, matching: find.byType(RawImage)),
    );
    expect((raw.image!.width, raw.image!.height), (200, 204));
    expect(raw.fit, BoxFit.contain);
    expect(raw.color, isNull);

    await pump(tester, LoginScreen(loading: true, onContinue: () {}));
    expect(logo, findsNothing);
    await pump(tester, const LoginScreen());
    expect(logo, findsNothing);
  });

  testWidgets('/login abre la pantalla y permite volver al inicio en debug', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pruebas de desarrollo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(Routes.login, '/login');
    await tester.tap(find.byTooltip('Abrir las pruebas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver al inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Crear JAM'), findsOneWidget);
  });
}
