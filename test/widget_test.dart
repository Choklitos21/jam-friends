import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yt_jam/app.dart';

void main() {
  testWidgets('app boots on the home route', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MusicJamApp()));
    await tester.pumpAndSettle();

    expect(find.text('Music Jam'), findsOneWidget);
    expect(find.text('Crear JAM'), findsOneWidget);
  });

  testWidgets('navigates to a JAM sub-route', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MusicJamApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('JAM demo'));
    await tester.pumpAndSettle();
    expect(find.text('JAM demo'), findsOneWidget);

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsOneWidget);
  });
}
