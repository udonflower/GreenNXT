import 'package:flutter/material.dart';

class AppColors {
  static const Color canvas = Color(0xFFF8FAFC);
  static const Color card = Color(0xFFFFFFFF);
  static const Color primary = Color(0xFF059669);
  static const Color teal = Color(0xFF0D9488);
  static const Color ink = Color(0xFF0F172A);
  static const Color muted = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);

  static const Color optimal = Color(0xFF059669);
  static const Color optimalBg = Color(0xFFECFDF5);
  static const Color warning = Color(0xFFD97706);
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color breach = Color(0xFFDC2626);
  static const Color breachBg = Color(0xFFFEF2F2);

  static const Color pzemBlue = Color(0xFF0284C7);
  static const Color darkPanel = Color(0xFF1E293B);

  static Color statusColor(String gbiStatus) {
    switch (gbiStatus.toUpperCase()) {
      case 'BREACH':
        return breach;
      case 'WARNING':
        return warning;
      default:
        return optimal;
    }
  }

  static Color statusBg(String gbiStatus) {
    switch (gbiStatus.toUpperCase()) {
      case 'BREACH':
        return breachBg;
      case 'WARNING':
        return warningBg;
      default:
        return optimalBg;
    }
  }
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.primary,
    secondary: AppColors.teal,
    surface: AppColors.card,
    onSurface: AppColors.ink,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.canvas,
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.card,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
  );
}
