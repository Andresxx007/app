import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta Bitácora: navy / royal + acento teal contenido (sin verde “banco”).
class AppColors {
  static const navy = Color(0xFF03244F);
  static const navyDeep = Color(0xFF021A3A);
  static const royal = Color(0xFF0A3A7A);
  static const teal = Color(0xFF0E8A86); // acento, no protagonista
  static const tealDark = Color(0xFF0A6B68);
  static const cyan = Color(0xFF2BB8C8);
  static const tealWash = Color(0xFFE8F4F4);
  static const softBlue = Color(0xFFEEF3F9);
  static const bgLight = Color(0xFFF7F9FC);
  static const income = Color(0xFF1F9D57);
  static const expense = Color(0xFFD64545);
  static const inkMutedLight = Color(0xFF4A5D70);
  static const inkMutedDark = Color(0xFF9BB0C5);
  static const line = Color(0xFFD5E0EC);
  static const heroA = Color(0xFF03244F);
  static const heroB = Color(0xFF0A3A7A);
  static const heroC = Color(0xFF0E5A70);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final baseText = GoogleFonts.manropeTextTheme(
    ThemeData(brightness: brightness).textTheme,
  );
  final display = GoogleFonts.fraunces;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: dark ? AppColors.cyan : AppColors.navy,
    onPrimary: Colors.white,
    secondary: AppColors.teal,
    onSecondary: Colors.white,
    tertiary: AppColors.cyan,
    onTertiary: AppColors.navy,
    error: AppColors.expense,
    onError: Colors.white,
    surface: dark ? AppColors.navy : Colors.white,
    onSurface: dark ? Colors.white : AppColors.navy,
    surfaceContainerHighest: dark
        ? const Color(0xFF0A3366)
        : AppColors.softBlue,
    outline: dark ? const Color(0xFF2A4A70) : AppColors.line,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.navyDeep : AppColors.bgLight,
    canvasColor: dark ? AppColors.navyDeep : AppColors.bgLight,
    textTheme: baseText.copyWith(
      displayLarge: display(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
        letterSpacing: -0.5,
      ),
      displayMedium: display(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      displaySmall: display(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
        letterSpacing: -0.6,
      ),
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: scheme.onSurface,
        fontSize: 24,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        fontSize: 20,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        fontSize: 16,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        height: 1.45,
        fontSize: 16,
        color: scheme.onSurface,
        fontWeight: FontWeight.w500,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        height: 1.45,
        fontSize: 14,
        color: dark ? AppColors.inkMutedDark : AppColors.inkMutedLight,
        fontWeight: FontWeight.w500,
      ),
      bodySmall: baseText.bodySmall?.copyWith(
        fontSize: 13,
        color: dark ? AppColors.inkMutedDark : AppColors.inkMutedLight,
        fontWeight: FontWeight.w500,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        fontSize: 15,
      ),
    ),
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: dark ? AppColors.navyDeep : Colors.white,
      foregroundColor: scheme.onSurface,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleTextStyle: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        fontSize: 22,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? const Color(0xFF0A3366) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outline),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.navy.withValues(alpha: 0.4),
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: baseText.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        minimumSize: const Size.fromHeight(54),
        side: const BorderSide(color: AppColors.navy, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.tealDark,
        textStyle: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.navy,
      foregroundColor: Colors.white,
      extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF0A3366) : AppColors.softBlue,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: TextStyle(
        color: dark ? AppColors.inkMutedDark : AppColors.inkMutedLight,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(
        color: (dark ? AppColors.inkMutedDark : AppColors.inkMutedLight)
            .withValues(alpha: 0.85),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.navy, width: 1.8),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? AppColors.navy : Colors.white,
      elevation: 0,
      height: 72,
      indicatorColor: AppColors.softBlue,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected
              ? AppColors.navy
              : (dark ? AppColors.inkMutedDark : AppColors.inkMutedLight),
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected
              ? AppColors.navy
              : (dark ? AppColors.inkMutedDark : AppColors.inkMutedLight),
        );
      }),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outline.withValues(alpha: 0.7),
      thickness: 1,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.softBlue,
      selectedColor: AppColors.navy,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      secondaryLabelStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.navy,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? AppColors.navy : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        fontSize: 20,
      ),
    ),
  );
}
