import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accent_palette.dart';

/// Paleta Bitácora v2 — navy noche + acento cian / royal.
/// Colores literales solo aquí y en [accent_palette.dart].
/// En widgets: `context.tokens` / `ColorScheme`.
class AppColors {
  // —— Marca (compatibilidad de nombres) ——
  static const navy = Color(0xFF0A1D38);
  static const navyDeep = Color(0xFF061226);
  static const royal = Color(0xFF0B3C80);
  static const teal = Color(0xFF0E8A86);
  static const tealDark = Color(0xFF0A6B68);
  static const cyan = Color(0xFF4CD0DE);
  static const tealWash = Color(0xFFE8F4F4);
  static const softBlue = Color(0xFFE6EEF8);
  static const bgLight = Color(0xFFF3F6FB);

  static const income = Color(0xFF177A44);
  static const incomeFill = Color(0xFF1F9D57);
  static const expense = Color(0xFFC23B3B);
  static const expenseFill = Color(0xFFD64545);
  static const warning = Color(0xFF8A5200);
  static const inkMutedLight = Color(0xFF4A5D75);
  static const inkMutedDark = Color(0xFFA3B5CE);
  static const line = Color(0xFFE1E9F3);

  // —— Capas noche (contraste suave, sin negro puro) ——
  static const nightBg = Color(0xFF07111F);
  static const nightCard = Color(0xFF122847);
  static const nightElevated = Color(0xFF1A3558);
  static const nightBubble = Color(0xFF1E3F6A);
  static const nightNav = Color(0xFF0C1A30);
  static const nightText = Color(0xFFEEF4FC);
  static const nightMuted = Color(0xFFA9BBD4);
  static const nightAccent = Color(0xFF4CD0DE);
  static const nightIncome = Color(0xFF5BD68A);
  static const nightExpense = Color(0xFFFF8A80);
  static const nightWarning = Color(0xFFFFC266);
  static const nightHairline = Color(0x1AFFFFFF); // blanco ~10 %

  // —— Día ——
  static const dayBg = Color(0xFFF6F8FC);
  static const dayCard = Color(0xFFFFFFFF);
  static const dayBubble = Color(0xFFE6EEF8);
  static const dayText = Color(0xFF0A1D38);
  static const dayMuted = Color(0xFF4A5D75);
  static const dayAccent = Color(0xFF0B3C80);
  static const dayWarning = Color(0xFF8A5200);
  static const dayWarningSurface = Color(0xFFFFF1D6);
  static const dayBorder = Color(0xFFE1E9F3);

  // —— Hero (igual en ambos modos) ——
  static const heroA = Color(0xFF0B3C80);
  static const heroB = Color(0xFF072F66);
  static const heroC = Color(0xFF03244F);
  static const heroText = Color(0xFFFFFFFF);
  static const heroMuted = Color(0xB3FFFFFF);
  static const heroWarning = Color(0xFFFFD98F);

  // Alias legacy
  static const cardDark = nightCard;
  static const outlineDark = Color(0xFF2A4A70);
}

/// Tokens semánticos (claro/oscuro) vía ThemeExtension.
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.income,
    required this.expense,
    required this.warning,
    required this.warningSurface,
    required this.cardSurface,
    required this.elevatedSurface,
    required this.mutedText,
    required this.text,
    required this.accent,
    required this.onAccent,
    required this.heroGradient,
    required this.pageBackground,
    required this.chipFill,
    required this.cardBorder,
    required this.cardShadows,
    required this.navBackground,
  });

  final Color income;
  final Color expense;
  final Color warning;
  final Color warningSurface;
  final Color cardSurface;
  final Color elevatedSurface;
  final Color mutedText;
  final Color text;
  final Color accent;
  final Color onAccent;
  final List<Color> heroGradient;
  final Color pageBackground;
  final Color chipFill;
  final Color cardBorder;
  final List<BoxShadow> cardShadows;
  final Color navBackground;

  static AppTokens light([AccentPreset accent = accentBitacora]) => AppTokens(
        income: AppColors.income,
        expense: AppColors.expense,
        warning: AppColors.dayWarning,
        warningSurface: AppColors.dayWarningSurface,
        cardSurface: AppColors.dayCard,
        elevatedSurface: AppColors.dayCard,
        mutedText: AppColors.dayMuted,
        text: AppColors.dayText,
        accent: accent.dayAccent,
        onAccent: accent.dayOnAccent,
        heroGradient: accent.heroGradient,
        pageBackground: AppColors.dayBg,
        chipFill: AppColors.dayBubble,
        cardBorder: AppColors.dayBorder,
        cardShadows: const [
          BoxShadow(
            color: Color(0x140A1D38),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
          BoxShadow(
            color: Color(0x080A1D38),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
        navBackground: AppColors.dayCard,
      );

  static AppTokens dark([AccentPreset accent = accentBitacora]) => AppTokens(
        income: AppColors.nightIncome,
        expense: AppColors.nightExpense,
        warning: AppColors.nightWarning,
        warningSurface: const Color(0x33FFC266),
        cardSurface: AppColors.nightCard,
        elevatedSurface: AppColors.nightElevated,
        mutedText: AppColors.nightMuted,
        text: AppColors.nightText,
        accent: accent.nightAccent,
        onAccent: accent.nightOnAccent,
        heroGradient: accent.nightHeroGradient,
        pageBackground: AppColors.nightBg,
        chipFill: AppColors.nightBubble,
        cardBorder: AppColors.nightHairline,
        cardShadows: [
          const BoxShadow(
            color: Color(0x73000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
          BoxShadow(
            color: accent.nightAccent.withValues(alpha: 0.14),
            blurRadius: 32,
            offset: const Offset(0, 6),
          ),
        ],
        navBackground: AppColors.nightNav,
      );

  @override
  AppTokens copyWith({
    Color? income,
    Color? expense,
    Color? warning,
    Color? warningSurface,
    Color? cardSurface,
    Color? elevatedSurface,
    Color? mutedText,
    Color? text,
    Color? accent,
    Color? onAccent,
    List<Color>? heroGradient,
    Color? pageBackground,
    Color? chipFill,
    Color? cardBorder,
    List<BoxShadow>? cardShadows,
    Color? navBackground,
  }) {
    return AppTokens(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      warning: warning ?? this.warning,
      warningSurface: warningSurface ?? this.warningSurface,
      cardSurface: cardSurface ?? this.cardSurface,
      elevatedSurface: elevatedSurface ?? this.elevatedSurface,
      mutedText: mutedText ?? this.mutedText,
      text: text ?? this.text,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      heroGradient: heroGradient ?? this.heroGradient,
      pageBackground: pageBackground ?? this.pageBackground,
      chipFill: chipFill ?? this.chipFill,
      cardBorder: cardBorder ?? this.cardBorder,
      cardShadows: cardShadows ?? this.cardShadows,
      navBackground: navBackground ?? this.navBackground,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSurface: Color.lerp(warningSurface, other.warningSurface, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      text: Color.lerp(text, other.text, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      heroGradient: [
        for (var i = 0; i < heroGradient.length; i++)
          Color.lerp(
            heroGradient[i],
            other.heroGradient[i.clamp(0, other.heroGradient.length - 1)],
            t,
          )!,
      ],
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
      chipFill: Color.lerp(chipFill, other.chipFill, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardShadows: t < 0.5 ? cardShadows : other.cardShadows,
      navBackground: Color.lerp(navBackground, other.navBackground, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ?? AppTokens.light();

  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

extension TabularText on TextStyle {
  TextStyle get tabular => copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        fontFamily: 'Manrope',
      );
}

SystemUiOverlayStyle systemOverlay(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  final tokens = theme.extension<AppTokens>() ??
      (dark ? AppTokens.dark() : AppTokens.light());
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: tokens.navBackground,
    systemNavigationBarIconBrightness:
        dark ? Brightness.light : Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );
}

ThemeData buildTheme(
  Brightness brightness, {
  AccentPreset accent = accentBitacora,
}) {
  final dark = brightness == Brightness.dark;
  final tokens = dark ? AppTokens.dark(accent) : AppTokens.light(accent);

  const family = 'Manrope';
  TextStyle manrope({
    double? size,
    FontWeight? weight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  final scheme = ColorScheme(
    brightness: brightness,
    primary: tokens.accent,
    onPrimary: tokens.onAccent,
    secondary: tokens.accent,
    onSecondary: tokens.onAccent,
    tertiary: dark ? AppColors.nightWarning : AppColors.teal,
    onTertiary: dark ? AppColors.nightBg : Colors.white,
    error: tokens.expense,
    onError: Colors.white,
    surface: tokens.cardSurface,
    onSurface: tokens.text,
    onSurfaceVariant: tokens.mutedText,
    surfaceContainerLowest: tokens.pageBackground,
    surfaceContainerLow: tokens.pageBackground,
    surfaceContainer: tokens.cardSurface,
    surfaceContainerHigh: tokens.elevatedSurface,
    surfaceContainerHighest: tokens.chipFill,
    outline: tokens.cardBorder,
    outlineVariant: tokens.cardBorder,
    shadow: dark ? const Color(0x88000000) : const Color(0x1A0A1D38),
    scrim: const Color(0x99000000),
    inverseSurface: dark ? AppColors.dayCard : AppColors.nightCard,
    onInverseSurface: dark ? AppColors.dayText : AppColors.nightText,
    inversePrimary: dark ? AppColors.dayAccent : AppColors.nightAccent,
    primaryContainer: tokens.chipFill,
    onPrimaryContainer: tokens.text,
    secondaryContainer: tokens.chipFill,
    onSecondaryContainer: tokens.text,
    tertiaryContainer: tokens.warningSurface,
    onTertiaryContainer: tokens.warning,
    errorContainer: tokens.expense.withValues(alpha: 0.16),
    onErrorContainer: tokens.expense,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: family,
    colorScheme: scheme,
  );

  return base.copyWith(
    extensions: [tokens],
    scaffoldBackgroundColor: tokens.pageBackground,
    canvasColor: tokens.pageBackground,
    dividerColor: tokens.cardBorder,
    textTheme: TextTheme(
      displayLarge: manrope(
        size: 40,
        weight: FontWeight.w800,
        color: tokens.text,
        letterSpacing: -0.5,
      ),
      displayMedium: manrope(
        size: 34,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
      displaySmall: manrope(
        size: 38,
        weight: FontWeight.w800,
        color: tokens.text,
        letterSpacing: -0.6,
      ),
      headlineMedium: manrope(
        size: 24,
        weight: FontWeight.w800,
        color: tokens.text,
        letterSpacing: -0.3,
      ),
      headlineSmall: manrope(
        size: 20,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
      titleLarge: manrope(
        size: 20,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
      titleMedium: manrope(
        size: 16,
        weight: FontWeight.w700,
        color: tokens.text,
      ),
      titleSmall: manrope(
        size: 14,
        weight: FontWeight.w700,
        color: tokens.text,
      ),
      bodyLarge: manrope(
        size: 16,
        weight: FontWeight.w500,
        color: tokens.text,
        height: 1.45,
      ),
      bodyMedium: manrope(
        size: 14,
        weight: FontWeight.w500,
        color: tokens.mutedText,
        height: 1.45,
      ),
      bodySmall: manrope(
        size: 13,
        weight: FontWeight.w500,
        color: tokens.mutedText,
      ),
      labelLarge: manrope(
        size: 15,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
      labelMedium: manrope(
        size: 12,
        weight: FontWeight.w700,
        color: tokens.mutedText,
      ),
      labelSmall: manrope(
        size: 11,
        weight: FontWeight.w700,
        color: tokens.mutedText,
      ),
    ),
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: tokens.pageBackground,
      foregroundColor: tokens.text,
      systemOverlayStyle: systemOverlay(base.copyWith(extensions: [tokens])),
      titleTextStyle: manrope(
        size: 22,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: tokens.cardSurface,
      shadowColor: dark ? const Color(0x66000000) : const Color(0x140A1D38),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: tokens.cardBorder),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tokens.accent,
        foregroundColor: tokens.onAccent,
        disabledBackgroundColor: tokens.accent.withValues(alpha: 0.35),
        disabledForegroundColor: tokens.onAccent.withValues(alpha: 0.7),
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        elevation: dark ? 0 : 2,
        shadowColor: tokens.accent.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: manrope(size: 16, weight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tokens.accent,
        minimumSize: const Size.fromHeight(54),
        side: BorderSide(color: tokens.accent.withValues(alpha: 0.45), width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: manrope(size: 15, weight: FontWeight.w800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.accent,
        textStyle: manrope(size: 14, weight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: tokens.accent,
      foregroundColor: tokens.onAccent,
      extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: dark ? 6 : 3,
      focusElevation: dark ? 8 : 4,
      highlightElevation: dark ? 10 : 5,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: tokens.accent,
      selectionColor: tokens.accent.withValues(alpha: 0.28),
      selectionHandleColor: tokens.accent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? tokens.elevatedSurface : tokens.chipFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: manrope(
        size: 14,
        weight: FontWeight.w600,
        color: tokens.mutedText,
      ),
      floatingLabelStyle: manrope(
        size: 14,
        weight: FontWeight.w700,
        color: tokens.accent,
      ),
      hintStyle: manrope(
        size: 15,
        weight: FontWeight.w500,
        color: tokens.mutedText,
      ),
      prefixStyle: manrope(
        size: 17,
        weight: FontWeight.w700,
        color: tokens.text,
      ),
      suffixStyle: manrope(
        size: 14,
        weight: FontWeight.w600,
        color: tokens.mutedText,
      ),
      prefixIconColor: tokens.accent,
      suffixIconColor: tokens.mutedText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: tokens.cardBorder.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: tokens.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: tokens.expense),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: tokens.accent,
      unselectedLabelColor: tokens.mutedText,
      labelStyle: manrope(size: 14, weight: FontWeight.w800),
      unselectedLabelStyle: manrope(size: 14, weight: FontWeight.w600),
      indicatorColor: tokens.accent,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: tokens.cardBorder,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: tokens.navBackground,
      elevation: 0,
      height: 74,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      indicatorColor: dark
          ? tokens.accent.withValues(alpha: 0.28)
          : tokens.accent.withValues(alpha: 0.14),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return manrope(
          size: 12,
          weight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? tokens.accent : tokens.mutedText,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected ? tokens.accent : tokens.mutedText,
        );
      }),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.cardBorder.withValues(alpha: dark ? 1 : 0.9),
      thickness: 1,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: tokens.chipFill,
      selectedColor: tokens.accent,
      labelStyle: manrope(weight: FontWeight.w700, color: tokens.text),
      secondaryLabelStyle:
          manrope(weight: FontWeight.w700, color: tokens.onAccent),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? tokens.elevatedSurface : tokens.accent,
      contentTextStyle: manrope(
        weight: FontWeight.w600,
        color: dark ? tokens.text : tokens.onAccent,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.cardSurface,
      modalBackgroundColor: tokens.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.cardSurface,
      elevation: dark ? 8 : 4,
      shadowColor: dark ? const Color(0x88000000) : const Color(0x220A1D38),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: manrope(
        size: 20,
        weight: FontWeight.w800,
        color: tokens.text,
      ),
      contentTextStyle: manrope(
        size: 15,
        weight: FontWeight.w600,
        color: tokens.mutedText,
        height: 1.45,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: tokens.text,
      textColor: tokens.text,
      subtitleTextStyle: manrope(
        size: 13,
        weight: FontWeight.w500,
        color: tokens.mutedText,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return Colors.white;
        return null;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return tokens.accent;
        return null;
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tokens.accent,
      circularTrackColor: tokens.chipFill,
    ),
    iconTheme: IconThemeData(color: tokens.text),
  );
}
