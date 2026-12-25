import 'package:flutter/material.dart';

/// The Waha identity: one maroon with one soft pink for actions and
/// selection, one green for checkout and success, one red for delete and
/// errors. Poppins for Latin text and Cairo for Arabic.
class AppColors {
  AppColors._();
  static const seed = Color(0xFF6B1A2A);
  static const primary = Color(0xFF8F4952);
  static const primarySoft = Color(0xFFFFE9E9);
  static const onPrimarySoft = Color(0xFF5C1F2C);
  static const success = Color(0xFF388E3C);
  static const danger = Color(0xFFE53935);
}

/// Status colors that stay readable in both brightnesses. Use these for
/// text and icons; filled buttons use [AppColors.success] with white.
/// Errors and delete actions use [ColorScheme.error].
extension AppStatusColors on ColorScheme {
  Color get success => brightness == Brightness.light
      ? AppColors.success
      : const Color(0xFF81C784);
  Color get successSoft => success.withValues(alpha: 0.14);
}

ThemeData buildAppTheme(Brightness brightness, String languageCode) {
  final light = brightness == Brightness.light;
  var scheme = ColorScheme.fromSeed(
      seedColor: AppColors.seed, brightness: brightness);
  // The generated secondary family is a second maroon and pink; fold it
  // into the primary one.
  scheme = scheme.copyWith(
    secondary: scheme.primary,
    onSecondary: scheme.onPrimary,
    secondaryContainer: scheme.primaryContainer,
    onSecondaryContainer: scheme.onPrimaryContainer,
  );
  if (light) {
    scheme = scheme.copyWith(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primarySoft,
      onPrimaryContainer: AppColors.onPrimarySoft,
      secondary: AppColors.primary,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.primarySoft,
      onSecondaryContainer: AppColors.onPrimarySoft,
      error: AppColors.danger,
      onError: Colors.white,
      surface: const Color(0xFFFFF8F7),
      onSurface: const Color(0xFF22191A),
      onSurfaceVariant: const Color(0xFF857374),
      outline: const Color(0xFF857374),
      surfaceContainerLowest: const Color(0xFFF9EEED),
      outlineVariant: const Color(0xFFD9C3C5),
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
