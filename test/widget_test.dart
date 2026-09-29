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
    expect(find.textContaining('Backend OK'), findsOneWidget);
  });

  testWidgets('navigates to a JAM sub-route', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('JAM demo'));
    await tester.pumpAndSettle();
    expect(find.text('JAM demo'), findsOneWidget);

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsOneWidget);
  });
}
