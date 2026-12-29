import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

abstract final class JamColors {
  static const brand = AppTheme.seed;
  static const ambient = Color(0xFF651420);
  static const ground = Color(0xFF1E070D);
  static const surface = Color(0xFF3A1019);
  static const text = Color(0xFFFFF0E8);
  static const textMuted = Color(0xFFE8BFB8);
  static const track = Color(0xFF7D3A42);
  static const error = Color(0xFFFFC2B5);

  static const listeners = [
    Color(0xFFFFE6CF),
    Color(0xFFFFB13D),
    Color(0xFFFF9DB4),
    Color(0xFFA3E4CB),
  ];
}

abstract final class JamSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const ms = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
}

abstract final class JamRadius {
  static const artwork = 12.0;
}

abstract final class JamTheme {
  static final data = ThemeData(
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: JamColors.brand,
          brightness: Brightness.dark,
        ).copyWith(
          surface: JamColors.ground,
          surfaceContainer: JamColors.surface,
          onSurface: JamColors.text,
          onSurfaceVariant: JamColors.textMuted,
          outlineVariant: JamColors.track,
          error: JamColors.error,
        ),
    scaffoldBackgroundColor: JamColors.ground,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontSize: 26,
        height: 32 / 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 22 / 16, letterSpacing: 0),
      bodyMedium: TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: 0),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ).apply(bodyColor: JamColors.text, displayColor: JamColors.text),
  );
}
