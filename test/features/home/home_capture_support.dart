import 'dart:io';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yt_jam/features/home/presentation/home_screen.dart';

const captureHome = bool.fromEnvironment('CAPTURE_HOME');
const homeCaptureBoundary = ValueKey('home-capture');

Future<void> loadHomeFonts() async {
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
  await (FontLoader('MaterialIcons')..addFont(
        File('$fonts/MaterialIcons-Regular.otf')
            .readAsBytes()
            .then(ByteData.sublistView),
      ))
      .load();
}

Future<void> saveHomeCapture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(homeCaptureBoundary),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      final output = Directory('/tmp/ytjam-home');
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<MemoryImage> sampleHomePhoto(WidgetTester tester) async {
  final bytes = await tester.runAsync(() async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();
    canvas.drawColor(const Color(0xFFB4D6CA), BlendMode.src);
    canvas.drawCircle(
      const Offset(73, 22),
      25,
      paint..color = const Color(0xFFF4D28D),
    );
    canvas.drawOval(
      const Rect.fromLTWH(14, 62, 70, 62),
      paint..color = const Color(0xFF671929),
    );
    canvas.drawCircle(
      const Offset(47, 41),
      26,
      paint..color = const Color(0xFF392019),
    );
    canvas.drawOval(
      const Rect.fromLTWH(28, 24, 38, 48),
      paint..color = const Color(0xFFDB9B77),
    );
    canvas.drawArc(
      const Rect.fromLTWH(23, 17, 45, 43),
      3.1,
      3.4,
      true,
      paint..color = const Color(0xFF392019),
    );
    for (final x in [38.0, 55.0]) {
      canvas.drawCircle(
        Offset(x, 46),
        2,
        paint..color = const Color(0xFF392019),
      );
    }
    canvas.drawArc(
      const Rect.fromLTWH(41, 50, 13, 12),
      0.2,
      2.6,
      false,
      paint..color = const Color(0xFF671929),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(96, 96);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
      picture.dispose();
    }
  });
  return MemoryImage(bytes!);
}

Future<void> loadHomePhoto(WidgetTester tester, MemoryImage photo) async {
  await tester.runAsync(
    () => precacheImage(photo, tester.element(find.byType(HomeScreen))),
  );
  await tester.pumpAndSettle();
  expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
}
