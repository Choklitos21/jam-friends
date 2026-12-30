import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yt_jam/app.dart';
import 'package:yt_jam/core/supabase/backend_health.dart';

Widget buildApp() => ProviderScope(
  overrides: [
    backendHealthProvider.overrideWith((ref) async => DateTime.utc(2026)),
  ],
  child: const MusicJamApp(),
);

void main() {
  testWidgets('app boots on the home route', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Music Jam'), findsOneWidget);
    expect(find.text('Crear JAM'), findsOneWidget);
    expect(find.text('Sin JAM activa'), findsOneWidget);
    expect(find.textContaining('Backend OK'), findsNothing);
    expect(find.text('JAM demo'), findsNothing);
    expect(find.text('Link /j/ABC123'), findsNothing);
    expect(find.text('Prueba de Spotify'), findsNothing);
    expect(find.text('Prueba del reproductor'), findsNothing);
  });

  testWidgets(
    'Inicio navega a Crear y Unirse, y permite volver desde Pruebas',
    (tester) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      for (final label in ['Crear JAM', 'Unirse a JAM']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('Sin JAM activa'), findsNothing);
        expect(find.text(label), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Sin JAM activa'), findsOneWidget);
      }
      await tester.tap(find.text('Pruebas de desarrollo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link /j/ABC123'));
      await tester.pumpAndSettle();
      expect(find.text('Invitación ABC123'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver al inicio'));
      await tester.pumpAndSettle();
      expect(find.text('Sin JAM activa'), findsOneWidget);
    },
  );

  testWidgets('navigates to a JAM sub-route', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pruebas de desarrollo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Backend OK'), findsOneWidget);
    await tester.tap(find.text('JAM demo'));
    await tester.pumpAndSettle();
    expect(find.text('JAM demo'), findsOneWidget);

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsOneWidget);
  });
}
