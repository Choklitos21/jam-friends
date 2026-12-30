import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yt_jam/features/home/presentation/home_screen.dart';

import 'home_capture_support.dart';

const _longName =
    'María Fernanda de los Ángeles Restrepo Villamizar de la Fuente';

void main() {
  setUpAll(loadHomeFonts);

  for (final (file, size, scale, name) in [
    ('movil', const Size(411, 914), 1.0, 'Lucía Torres'),
    ('pequena', const Size(320, 568), 1.0, 'Lucía Torres'),
    ('horizontal', const Size(914, 411), 1.0, 'Lucía Torres'),
    ('texto-200', const Size(411, 914), 2.0, 'Lucía Torres'),
    ('sin-foto', const Size(411, 914), 1.0, 'Ana del Río'),
    ('nombre-largo', const Size(411, 914), 1.0, _longName),
    ('pequena-200', const Size(320, 568), 2.0, _longName),
    ('horizontal-200', const Size(568, 320), 2.0, _longName),
  ]) {
    testWidgets('Inicio mantiene las acciones accesibles en $file', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var created = false;
      var joined = false;
      var signedOut = false;
      final photo = captureHome && (file == 'movil' || file == 'pequena')
          ? await sampleHomePhoto(tester)
          : null;
      await _pump(
        tester,
        size: size,
        scale: scale,
        home: HomeScreen(
          accountName: name,
          accountPhoto: photo,
          onSignOut: () async {
            signedOut = true;
          },
          onCreate: () => created = true,
          onJoin: () => joined = true,
        ),
      );
      expect(find.text('Hola, ${name.split(' ').first}'), findsOneWidget);
      expect(find.text('Sin JAM activa'), findsOneWidget);
      expect(find.text('Music Jam'), findsOneWidget);
      expect(
        find.text('Crea una JAM para escuchar en grupo o únete con un código.'),
        findsOneWidget,
      );
      expect(find.text('Pruebas de desarrollo'), findsNothing);
      expect(tester.takeException(), isNull);
      if (photo != null) await loadHomePhoto(tester, photo);
      if (captureHome) await saveHomeCapture(tester, file);

      final avatar = find.byTooltip('Menú de cuenta');
      expect(
        tester.getSemantics(avatar).getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      expect(tester.getSize(avatar).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(avatar).width, greaterThanOrEqualTo(48));
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Cerrar sesión'), findsOneWidget);
      final signOut = find.text('Cerrar sesión');
      await tester.ensureVisible(signOut);
      await tester.pumpAndSettle();
      await tester.tap(signOut);
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);

      for (final label in ['Crear JAM', 'Unirse a JAM']) {
        final action = find.bySemanticsLabel(label);
        expect(action, findsOneWidget);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
        await tester.tap(action);
        await tester.pumpAndSettle();
      }
      expect(created, isTrue);
      expect(joined, isTrue);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets(
    'el menú muestra los datos de cuenta y el acceso debug se puede activar',
    (tester) async {
      final photo = captureHome ? await sampleHomePhoto(tester) : null;
      var signedOut = false;
      var openedDev = false;
      await _pump(
        tester,
        home: HomeScreen(
          accountName: 'Lucía Torres',
          accountEmail: 'lucia@example.com',
          accountPhoto: photo,
          onSignOut: () async {
            signedOut = true;
          },
          onCreate: () {},
          onJoin: () {},
          onDev: () => openedDev = true,
        ),
      );
      if (photo != null) await loadHomePhoto(tester, photo);
      expect(find.text('Hola, Lucía'), findsOneWidget);
      expect(find.text('lucia@example.com'), findsNothing);
      if (captureHome) await saveHomeCapture(tester, 'inicio-debug');
      await tester.tap(find.byTooltip('Menú de cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Lucía Torres'), findsOneWidget);
      expect(find.text('lucia@example.com'), findsOneWidget);
      final menuInset = tester.getTopLeft(find.text('Cerrar sesión')).dx;
      expect(tester.getTopLeft(find.text('Lucía Torres')).dx, menuInset);
      expect(tester.getTopLeft(find.text('lucia@example.com')).dx, menuInset);
      if (captureHome) await saveHomeCapture(tester, 'menu-avatar');
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);
      await tester.tap(find.text('Pruebas de desarrollo'));
      expect(openedDev, isTrue);
    },
  );

  testWidgets('Inicio sin nombre usa saludo genérico y avatar de cuenta', (
    tester,
  ) async {
    await _pump(
      tester,
      home: HomeScreen(onSignOut: () async {}, onCreate: () {}, onJoin: () {}),
    );
    expect(find.text('Hola'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  for (final (label, guideline) in [
    ('contraste', textContrastGuideline),
    ('zonas táctiles', androidTapTargetGuideline),
    ('etiquetas', labeledTapTargetGuideline),
  ]) {
    testWidgets('Inicio cumple la guía de $label', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        home: HomeScreen(
          accountName: 'Lucía Torres',
          onSignOut: () async {},
          onCreate: () {},
          onJoin: () {},
          onDev: () {},
        ),
      );
      await expectLater(tester, meetsGuideline(guideline));
      semantics.dispose();
    });
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required HomeScreen home,
  Size size = const Size(411, 914),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: homeCaptureBoundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
