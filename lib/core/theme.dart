import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Satu set warna aplikasi (terang atau gelap).
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.primary,
    required this.primarySoft,
    required this.background,
    required this.surface,
    required this.border,
    required this.divider,
    required this.toggleTrack,
    required this.text,
    required this.textMuted,
    required this.income,
    required this.expense,
    required this.warning,
    required this.warningSoft,
    required this.warningBorder,
    required this.incomeBar,
  });

  final Brightness brightness;
  final Color primary,
      primarySoft,
      background,
      surface,
      border,
      divider,
      toggleTrack,
      text,
      textMuted,
      income,
      expense,
      warning,
      warningSoft,
      warningBorder,
      incomeBar;

  /// Palet "Sage Calm" — sama persis dengan desain di kanvas.
  static const light = AppPalette(
    brightness: Brightness.light,
    primary: Color(0xFF2F6B63),
    primarySoft: Color(0xFFE3EFEC),
    background: Color(0xFFF6F7F4),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE3E6E1),
    divider: Color(0xFFEEF0EC),
    toggleTrack: Color(0xFFE9ECE7),
    text: Color(0xFF1D2826),
    textMuted: Color(0xFF5F6B68),
    income: Color(0xFF2E7D5B),
    expense: Color(0xFFB5523B),
    warning: Color(0xFFC08A2E),
    warningSoft: Color(0xFFFBF1E3),
    warningBorder: Color(0xFFEBD3A8),
    incomeBar: Color(0xFFA9CFC6),
  );

  /// Versi gelap: primary tetap cukup gelap agar teks putih di atasnya terbaca.
  static const dark = AppPalette(
    brightness: Brightness.dark,
    primary: Color(0xFF3B8579),
    primarySoft: Color(0xFF1E3330),
    background: Color(0xFF111614),
    surface: Color(0xFF1A201E),
    border: Color(0xFF2B3431),
    divider: Color(0xFF242C29),
    toggleTrack: Color(0xFF252D2A),
    text: Color(0xFFE5ECE9),
    textMuted: Color(0xFF9AA8A4),
    income: Color(0xFF6CC49A),
    expense: Color(0xFFE38B73),
    warning: Color(0xFFE0B25E),
    warningSoft: Color(0xFF2E2719),
    warningBorder: Color(0xFF5A4724),
    incomeBar: Color(0xFF3E6F66),
  );
}

/// Warna aktif. Berupa getter (bukan const) agar ikut berganti saat mode gelap
/// diubah; seluruh pohon widget dibangun ulang ketika palet berganti
/// (lihat main.dart).
class AppColors {
  static AppPalette palette = AppPalette.light;

  static bool get isDark => palette.brightness == Brightness.dark;
  static Color get primary => palette.primary;
  static Color get primarySoft => palette.primarySoft;
  static Color get background => palette.background;
  static Color get surface => palette.surface;
  static Color get border => palette.border;
  static Color get divider => palette.divider;
  static Color get toggleTrack => palette.toggleTrack;
  static Color get text => palette.text;
  static Color get textMuted => palette.textMuted;
  static Color get income => palette.income;
  static Color get expense => palette.expense;
  static Color get warning => palette.warning;
  static Color get warningSoft => palette.warningSoft;
  static Color get warningBorder => palette.warningBorder;
  static Color get incomeBar => palette.incomeBar;

  /// Warna kategori untuk grafik (dipilih saat membuat kategori).
  static const categoryPalette = <int>[
    0xFF5E9C93, // teal
    0xFFD9B26A, // sand
    0xFF7C93B5, // slate blue
    0xFFC98A6B, // clay
    0xFF9DB58A, // sage
    0xFFA894B5, // lavender
    0xFFB9C4BF, // grey
  ];
}

/// Tema untuk [palette]; juga menjadikannya palet aktif [AppColors].
ThemeData buildAppTheme([AppPalette palette = AppPalette.light]) {
  AppColors.palette = palette;
  final base = ThemeData(
    useMaterial3: true,
    brightness: palette.brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: palette.primary,
      brightness: palette.brightness,
      primary: palette.primary,
      onPrimary: Colors.white,
      surface: palette.surface,
      onSurface: palette.text,
      error: palette.expense,
    ),
    scaffoldBackgroundColor: palette.background,
    dividerColor: palette.divider,
  );

  final textTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
  );

  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c),
      );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.primary),
      border: border(AppColors.border),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dialogTheme: DialogThemeData(backgroundColor: palette.surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: palette.surface),
  );
}
