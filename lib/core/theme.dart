import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palet "Sage Calm" — sama persis dengan desain di kanvas.
class AppColors {
  static const primary = Color(0xFF2F6B63);
  static const primarySoft = Color(0xFFE3EFEC);
  static const background = Color(0xFFF6F7F4);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E6E1);
  static const divider = Color(0xFFEEF0EC);
  static const toggleTrack = Color(0xFFE9ECE7);
  static const text = Color(0xFF1D2826);
  static const textMuted = Color(0xFF5F6B68);
  static const income = Color(0xFF2E7D5B);
  static const expense = Color(0xFFB5523B);
  static const warning = Color(0xFFC08A2E);
  static const incomeBar = Color(0xFFA9CFC6);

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

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      surface: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.background,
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
  );
}
