import 'package:flutter/material.dart';

/// The Waha identity: the maroon primary on warm surfaces, deep green and
/// gold as accents, Poppins for Latin text and Cairo for Arabic.
class AppColors {
  AppColors._();
  static const seed = Color(0xFF6B1A2A);
  static const primary = Color(0xFF9B4252);
  static const primarySoft = Color(0xFFF7E3E6);
  static const success = Color(0xFF2E7D32);
  static const deepGreen = Color(0xFF0F4A3A);
  static const gold = Color(0xFFE9C46A);
}

ThemeData buildAppTheme(Brightness brightness, String languageCode) {
  final light = brightness == Brightness.light;
  var scheme = ColorScheme.fromSeed(
      seedColor: AppColors.seed, brightness: brightness);
  if (light) {
    scheme = scheme.copyWith(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primarySoft,
      onPrimaryContainer: const Color(0xFF5C1F2C),
      surface: const Color(0xFFFDF6F6),
      onSurface: const Color(0xFF2A1A1D),
      onSurfaceVariant: const Color(0xFF7A6468),
      surfaceContainerLowest: Colors.white,
      outlineVariant: const Color(0xFFEBD9DC),
    );
  }
  final arabic = languageCode == 'ar';
  final cardColor =
      light ? scheme.surfaceContainerLowest : scheme.surfaceContainer;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: arabic ? 'Cairo' : 'Poppins',
    fontFamilyFallback: [arabic ? 'Poppins' : 'Cairo'],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
  );
}
