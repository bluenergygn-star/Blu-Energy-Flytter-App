import 'package:flutter/material.dart';

/// Couleurs de la charte blue energy (maquettes 2026).
class BE {
  static const blue = Color(0xFF0B4FBF);
  static const blueDeep = Color(0xFF173B73);
  static const blueLight = Color(0xFFE8EFFB);
  static const dark = Color(0xFF1A1F26);
  static const bg = Color(0xFFF4F5F9);
  static const ink = Color(0xFF0B1222);
  static const shadow = [BoxShadow(color: Color(0x120B1222), blurRadius: 18, offset: Offset(0, 6))];
  static const card = Colors.white;
  static const border = Color(0xFFEDF0F4);
  static const text = Color(0xFF1A1F26);
  static const muted = Color(0xFF6B7380);
  static const faint = Color(0xFF9AA3AF);
  static const green = Color(0xFF1E8E3E);
  static const greenLight = Color(0xFFE5F5EA);
  static const red = Color(0xFFD93025);
  static const redLight = Color(0xFFFDECEC);
  static const orange = Color(0xFFC26A00);
  static const orangeLight = Color(0xFFFFF3E0);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Jakarta',
    colorScheme: ColorScheme.fromSeed(
      seedColor: BE.blue,
      primary: BE.blue,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: BE.bg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: BE.text, displayColor: BE.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: BE.bg,
      foregroundColor: BE.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
          fontFamily: 'Jakarta', fontSize: 17, fontWeight: FontWeight.w700, color: BE.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BE.blue,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BE.blue,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: BE.blue),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BE.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BE.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BE.blue, width: 1.5),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: BE.dark,
    ),
  );
}
