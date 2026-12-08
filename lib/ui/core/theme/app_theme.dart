import 'package:flutter/material.dart';

import '../../../domain/models/ojt_settings.dart';

/// Semantic color palette for all minimalist themes (neutral + single muted accent).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.surfaceSecondary,
    required this.lightAccent,
    required this.border,
    required this.primaryText,
    required this.onPrimaryPill,
    required this.accent,
    required this.onAccent,
    required this.accentDark,
    required this.accentShadow,
    required this.textSecondary,
    required this.textTertiary,
    required this.goalCardBg,
    required this.goalCardBorder,
    required this.goalCardText,
    required this.goalCardMuted,
    required this.goalCardTrack,
    required this.goalCardDivider,
  });

  final Brightness brightness;
  final Color background;
  final Color surfaceSecondary;
  final Color lightAccent;
  final Color border;
  final Color primaryText;
  final Color onPrimaryPill;
  final Color accent;
  final Color onAccent;
  final Color accentDark;
  final Color accentShadow;
  final Color textSecondary;
  final Color textTertiary;
  final Color goalCardBg;
  final Color goalCardBorder;
  final Color goalCardText;
  final Color goalCardMuted;
  final Color goalCardTrack;
  final Color goalCardDivider;

  static AppPalette forPreset(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.sageCream:
        return const AppPalette(
          brightness: Brightness.light,
          background: Color(0xFFFAF9F7),
          surfaceSecondary: Color(0xFFF2F1EF),
          lightAccent: Color(0xFFE8E7E3),
          border: Color(0xFFE0DEDA),
          primaryText: Color(0xFF2D3436),
          onPrimaryPill: Colors.white,
          accent: Color(0xFFA8B8A8),
          onAccent: Colors.white,
          accentDark: Color(0xFF7A8A7A),
          accentShadow: Color(0x4DA8B8A8),
          textSecondary: Color(0xFF636E72),
          textTertiary: Color(0xFF9CA3AF),
          goalCardBg: Color(0xFF2D3436),
          goalCardBorder: Color(0xFF2D3436),
          goalCardText: Colors.white,
          goalCardMuted: Color(0xFF9CA3AF),
          goalCardTrack: Color(0x1AFAF9F7),
          goalCardDivider: Color(0x0DFFFFFF),
        );
      case AppThemePreset.slateMist:
        return const AppPalette(
          brightness: Brightness.light,
          background: Color(0xFFF8F9FA),
          surfaceSecondary: Color(0xFFEFF1F4),
          lightAccent: Color(0xFFE4E7EC),
          border: Color(0xFFDCE0E6),
          primaryText: Color(0xFF263038),
          onPrimaryPill: Colors.white,
          accent: Color(0xFF8EA4B8),
          onAccent: Colors.white,
          accentDark: Color(0xFF647A8F),
          accentShadow: Color(0x4D8EA4B8),
          textSecondary: Color(0xFF5B6874),
          textTertiary: Color(0xFF94A0AB),
          goalCardBg: Color(0xFF263038),
          goalCardBorder: Color(0xFF263038),
          goalCardText: Colors.white,
          goalCardMuted: Color(0xFF94A0AB),
          goalCardTrack: Color(0x1AF8F9FA),
          goalCardDivider: Color(0x0DFFFFFF),
        );
      case AppThemePreset.warmStone:
        return const AppPalette(
          brightness: Brightness.light,
          background: Color(0xFFFAF8F5),
          surfaceSecondary: Color(0xFFF1EDE7),
          lightAccent: Color(0xFFE7E1D9),
          border: Color(0xFFDFD8CE),
          primaryText: Color(0xFF332E2A),
          onPrimaryPill: Colors.white,
          accent: Color(0xFFB8A38E),
          onAccent: Colors.white,
          accentDark: Color(0xFF8C7762),
          accentShadow: Color(0x4DB8A38E),
          textSecondary: Color(0xFF6B625A),
          textTertiary: Color(0xFF9E958C),
          goalCardBg: Color(0xFF332E2A),
          goalCardBorder: Color(0xFF332E2A),
          goalCardText: Colors.white,
          goalCardMuted: Color(0xFF9E958C),
          goalCardTrack: Color(0x1AFAF8F5),
          goalCardDivider: Color(0x0DFFFFFF),
        );
      case AppThemePreset.monochromeInk:
        return const AppPalette(
          brightness: Brightness.light,
          background: Color(0xFFFAFAFA),
          surfaceSecondary: Color(0xFFF1F1F1),
          lightAccent: Color(0xFFE6E6E6),
          border: Color(0xFFDDDDDD),
          primaryText: Color(0xFF1F2326),
          onPrimaryPill: Colors.white,
          accent: Color(0xFF555B60),
          onAccent: Colors.white,
          accentDark: Color(0xFF2C3135),
          accentShadow: Color(0x3D1F2326),
          textSecondary: Color(0xFF5F666C),
          textTertiary: Color(0xFF969DA3),
          goalCardBg: Color(0xFF1F2326),
          goalCardBorder: Color(0xFF1F2326),
          goalCardText: Colors.white,
          goalCardMuted: Color(0xFF969DA3),
          goalCardTrack: Color(0x1AFAFAFA),
          goalCardDivider: Color(0x0DFFFFFF),
        );
      case AppThemePreset.charcoalSageDark:
        return const AppPalette(
          brightness: Brightness.dark,
          background: Color(0xFF1A1D1E),
          surfaceSecondary: Color(0xFF232729),
          lightAccent: Color(0xFF2C3134),
          border: Color(0xFF32383B),
          primaryText: Color(0xFFF1F0EC),
          onPrimaryPill: Color(0xFF1A1D1E),
          accent: Color(0xFF96A896),
          onAccent: Color(0xFF16191A),
          accentDark: Color(0xFFB4C5B4),
          accentShadow: Color(0x3396A896),
          textSecondary: Color(0xFFA0A8AC),
          textTertiary: Color(0xFF6F787D),
          goalCardBg: Color(0xFF131617),
          goalCardBorder: Color(0xFF32383B),
          goalCardText: Color(0xFFF1F0EC),
          goalCardMuted: Color(0xFFA0A8AC),
          goalCardTrack: Color(0x1AF1F0EC),
          goalCardDivider: Color(0x14FFFFFF),
        );
      case AppThemePreset.espressoClayDark:
        return const AppPalette(
          brightness: Brightness.dark,
          background: Color(0xFF1C1917),
          surfaceSecondary: Color(0xFF26221F),
          lightAccent: Color(0xFF302B27),
          border: Color(0xFF38322E),
          primaryText: Color(0xFFF3EFEA),
          onPrimaryPill: Color(0xFF1C1917),
          accent: Color(0xFFB39C86),
          onAccent: Color(0xFF1C1917),
          accentDark: Color(0xFFCCB6A1),
          accentShadow: Color(0x33B39C86),
          textSecondary: Color(0xFFA89F96),
          textTertiary: Color(0xFF766E66),
          goalCardBg: Color(0xFF141210),
          goalCardBorder: Color(0xFF38322E),
          goalCardText: Color(0xFFF3EFEA),
          goalCardMuted: Color(0xFFA89F96),
          goalCardTrack: Color(0x1AF3EFEA),
          goalCardDivider: Color(0x14FFFFFF),
        );
    }
  }

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? background,
    Color? surfaceSecondary,
    Color? lightAccent,
    Color? border,
    Color? primaryText,
    Color? onPrimaryPill,
    Color? accent,
    Color? onAccent,
    Color? accentDark,
    Color? accentShadow,
    Color? textSecondary,
    Color? textTertiary,
    Color? goalCardBg,
    Color? goalCardBorder,
    Color? goalCardText,
    Color? goalCardMuted,
    Color? goalCardTrack,
    Color? goalCardDivider,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      surfaceSecondary: surfaceSecondary ?? this.surfaceSecondary,
      lightAccent: lightAccent ?? this.lightAccent,
      border: border ?? this.border,
      primaryText: primaryText ?? this.primaryText,
      onPrimaryPill: onPrimaryPill ?? this.onPrimaryPill,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentDark: accentDark ?? this.accentDark,
      accentShadow: accentShadow ?? this.accentShadow,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      goalCardBg: goalCardBg ?? this.goalCardBg,
      goalCardBorder: goalCardBorder ?? this.goalCardBorder,
      goalCardText: goalCardText ?? this.goalCardText,
      goalCardMuted: goalCardMuted ?? this.goalCardMuted,
      goalCardTrack: goalCardTrack ?? this.goalCardTrack,
      goalCardDivider: goalCardDivider ?? this.goalCardDivider,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surfaceSecondary:
          Color.lerp(surfaceSecondary, other.surfaceSecondary, t)!,
      lightAccent: Color.lerp(lightAccent, other.lightAccent, t)!,
      border: Color.lerp(border, other.border, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      onPrimaryPill: Color.lerp(onPrimaryPill, other.onPrimaryPill, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentDark: Color.lerp(accentDark, other.accentDark, t)!,
      accentShadow: Color.lerp(accentShadow, other.accentShadow, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      goalCardBg: Color.lerp(goalCardBg, other.goalCardBg, t)!,
      goalCardBorder: Color.lerp(goalCardBorder, other.goalCardBorder, t)!,
      goalCardText: Color.lerp(goalCardText, other.goalCardText, t)!,
      goalCardMuted: Color.lerp(goalCardMuted, other.goalCardMuted, t)!,
      goalCardTrack: Color.lerp(goalCardTrack, other.goalCardTrack, t)!,
      goalCardDivider: Color.lerp(goalCardDivider, other.goalCardDivider, t)!,
    );
  }
}

/// Convenience accessor for the active [AppPalette].
extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ??
      AppPalette.forPreset(AppThemePreset.sageCream);
}

/// Builds a calm, minimalist [ThemeData] for any [AppThemePreset].
class AppTheme {
  const AppTheme._();

  static ThemeData light() => fromPreset(AppThemePreset.sageCream);

  static ThemeData fromPreset(AppThemePreset preset) {
    final p = AppPalette.forPreset(preset);
    final isDark = p.brightness == Brightness.dark;

    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      primaryContainer: p.lightAccent,
      onPrimaryContainer: p.primaryText,
      secondary: p.primaryText,
      onSecondary: p.onPrimaryPill,
      secondaryContainer: p.surfaceSecondary,
      onSecondaryContainer: p.primaryText,
      tertiary: p.accentDark,
      onTertiary: p.onAccent,
      error: isDark ? const Color(0xFFD68989) : const Color(0xFFB35C5C),
      onError: isDark ? const Color(0xFF1A1D1E) : Colors.white,
      surface: p.background,
      onSurface: p.primaryText,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.surfaceSecondary,
      surfaceContainer: p.surfaceSecondary,
      surfaceContainerHigh: p.lightAccent,
      surfaceContainerHighest: p.lightAccent,
      onSurfaceVariant: p.textSecondary,
      outline: p.border,
      outlineVariant: p.border,
    );

    final baseTextTheme = TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w800,
        color: p.primaryText,
        letterSpacing: -0.6,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w800,
        color: p.primaryText,
        letterSpacing: -0.4,
      ),
      titleLarge: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w700,
        color: p.primaryText,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w700,
        color: p.primaryText,
      ),
      titleSmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w600,
        color: p.primaryText,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w500,
        fontSize: 14,
        color: p.primaryText,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w400,
        fontSize: 14,
        color: p.primaryText,
      ),
      bodySmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w500,
        fontSize: 12,
        color: p.textSecondary,
      ),
      labelLarge: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: p.primaryText,
      ),
      labelSmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w600,
        fontSize: 11,
        color: p.textSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      fontFamily: 'PlusJakartaSans',
      colorScheme: scheme,
      textTheme: baseTextTheme,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      extensions: <ThemeExtension<dynamic>>[p],
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardTheme(
        elevation: 0,
        color: p.background,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceSecondary,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        labelStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontWeight: FontWeight.w500,
          fontSize: 13,
          color: p.textSecondary,
        ),
        hintStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontWeight: FontWeight.w400,
          fontSize: 13,
          color: p.textTertiary,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentDark, width: 1.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: p.border),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.surfaceSecondary,
        headerForegroundColor: p.primaryText,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.background,
        dialBackgroundColor: p.surfaceSecondary,
        hourMinuteColor: p.surfaceSecondary,
        hourMinuteTextColor: p.primaryText,
        dayPeriodColor: p.lightAccent,
        dayPeriodTextColor: p.primaryText,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.primaryText,
          backgroundColor: p.background,
          disabledForegroundColor: p.textTertiary,
          side: BorderSide(color: p.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentDark,
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.goalCardBg,
        contentTextStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontWeight: FontWeight.w500,
          color: p.goalCardText,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
