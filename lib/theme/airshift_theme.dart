import 'package:flutter/material.dart';
import '../core/models.dart';
import '../core/science_engine.dart';

/// Stitch "Atmospheric Intelligence" Material 3 theme tokens & accessible AQI badges.
class AirShiftTheme {
  static const Color primary = Color(0xFF00646F), primaryContainer = Color(0xFF087F8C);
  static const Color secondary = Color(0xFF3E674E), secondaryContainer = Color(0xFFBDEACA), onSecondaryContainer = Color(0xFF264F37);
  static const Color error = Color(0xFFBA1A1A), errorContainer = Color(0xFFFFDAD6), onErrorContainer = Color(0xFF93000A);
  static final ThemeData lightTheme = _build(Brightness.light);
  static final ThemeData darkTheme = _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final d = b == Brightness.dark;
    final scheme = ColorScheme(
      brightness: b, primary: d ? const Color(0xFF79D4E2) : primary, onPrimary: d ? const Color(0xFF002429) : Colors.white,
      primaryContainer: primaryContainer, onPrimaryContainer: const Color(0xFFEFFDFF),
      secondary: d ? const Color(0xFFA4D1B2) : secondary, onSecondary: d ? const Color(0xFF0B2918) : Colors.white,
      secondaryContainer: d ? const Color(0xFF264F37) : secondaryContainer, onSecondaryContainer: d ? const Color(0xFFBFEDCD) : onSecondaryContainer,
      tertiary: d ? const Color(0xFF9AC5D1) : const Color(0xFF39606B), onTertiary: d ? const Color(0xFF00242D) : Colors.white,
      error: d ? const Color(0xFFFFB4AB) : error, onError: d ? const Color(0xFF690005) : Colors.white,
      errorContainer: d ? onErrorContainer : errorContainer, onErrorContainer: d ? errorContainer : onErrorContainer,
      surface: d ? const Color(0xFF101B25) : const Color(0xFFF4FAFF), onSurface: d ? const Color(0xFFE6F2F8) : const Color(0xFF091E27),
      onSurfaceVariant: d ? const Color(0xFFB0C4CC) : const Color(0xFF3E494A),
      surfaceContainerLowest: d ? const Color(0xFF1C2D38) : Colors.white, surfaceContainerLow: d ? const Color(0xFF16242E) : const Color(0xFFE8F6FF),
      surfaceContainer: d ? const Color(0xFF203340) : const Color(0xFFDCF1FF),
      outline: d ? const Color(0xFF9BB0B8) : const Color(0xFF566366), outlineVariant: d ? const Color(0xFF394B56) : const Color(0xFFBDC9CA),
    );
    return ThemeData(
      useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(color: scheme.surfaceContainerLowest, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.35)))),
      navigationBarTheme: NavigationBarThemeData(backgroundColor: scheme.surface.withValues(alpha: 0.94), indicatorColor: scheme.secondaryContainer, height: 76),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: scheme.surfaceContainerLowest, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: scheme.outlineVariant))),
    );
  }

  static ({Color bg, Color fg, IconData icon}) aqiVisual(int aqi, AqiStandard std) => switch (classifyAqi(aqi, std).severityLevel) {
        0 => (bg: const Color(0xFFD9F3E1), fg: const Color(0xFF1B5E20), icon: Icons.verified_outlined),
        1 => (bg: const Color(0xFFFFF0D6), fg: const Color(0xFF8A4B00), icon: Icons.info_outline),
        2 => (bg: const Color(0xFFFFE4CC), fg: const Color(0xFF9C4200), icon: Icons.shield_outlined),
        3 => (bg: errorContainer, fg: onErrorContainer, icon: Icons.warning_amber_rounded),
        4 => (bg: const Color(0xFFF3DAF8), fg: const Color(0xFF5E147D), icon: Icons.report_outlined),
        _ => (bg: const Color(0xFFEBCEE0), fg: const Color(0xFF4A1038), icon: Icons.dangerous_outlined),
      };
}
