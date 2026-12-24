import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Couleurs de la charte blue energy (maquettes 2026).
class BE {
  static const blue = Color(0xFF0B4FBF);
  static const blueDeep = Color(0xFF173B73);
  static const blueLight = Color(0xFFE8EFFB);
  static const dark = Color(0xFF1A1F26);
  static const bg = Color(0xFFF4F6FA);
  static const ink = Color(0xFF0B1222);
  static const card = Colors.white;
  static const border = Color(0xFFE6EAF1);
  static const text = Color(0xFF1A1F26);
  static const muted = Color(0xFF626B79);
  static const faint = Color(0xFF8590A0);
  static const green = Color(0xFF1E8E3E);
  static const greenLight = Color(0xFFE5F5EA);
  static const red = Color(0xFFD93025);
  static const redLight = Color(0xFFFDECEC);
  static const orange = Color(0xFFB85F00);
  static const orangeLight = Color(0xFFFFF3E0);

  /// Dégradé de marque (boutons forts, bandeaux).
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2B6BDD), blue],
  );

  /// Ombres à trois niveaux : fine (liste), moyenne (carte), forte (flottant).
  static const shadowSm = [
    BoxShadow(color: Color(0x0A0B1222), blurRadius: 6, offset: Offset(0, 2)),
  ];
  static const shadow = [
    BoxShadow(color: Color(0x0D0B1222), blurRadius: 4, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x120B1222), blurRadius: 22, offset: Offset(0, 8)),
  ];
  static const shadowLg = [
    BoxShadow(color: Color(0x140B1222), blurRadius: 8, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x1F0B1222), blurRadius: 36, offset: Offset(0, 16)),
  ];
}

/// Espacements (grille de 4 px).
class Sp {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Marge horizontale standard des écrans.
  static const page = EdgeInsets.symmetric(horizontal: 20);
}

/// Rayons d'angle.
class Rd {
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const xl = 28.0;
}

/// Styles de texte nommés pour les écrans (police Jakarta).
class BeText {
  static const display = TextStyle(
      fontFamily: 'Jakarta', 
      fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.1, color: BE.ink);
  static const h1 = TextStyle(
      fontFamily: 'Jakarta', 
      fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.6, height: 1.15, color: BE.ink);
  static const h2 = TextStyle(
      fontFamily: 'Jakarta', 
      fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.3, height: 1.2, color: BE.ink);
  static const title = TextStyle(
      fontFamily: 'Jakarta', fontSize: 16, fontWeight: FontWeight.w700, height: 1.25, color: BE.text);
  static const body = TextStyle(
      fontFamily: 'Jakarta', fontSize: 14, fontWeight: FontWeight.w500, height: 1.4, color: BE.text);
  static const caption = TextStyle(
      fontFamily: 'Jakarta', fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.35, color: BE.muted);
  static const label = TextStyle(
      fontFamily: 'Jakarta', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: BE.faint);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BE.blue,
    primary: BE.blue,
    onPrimary: Colors.white,
    secondary: BE.blueDeep,
    error: BE.red,
    surface: Colors.white,
  );
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Jakarta',
    colorScheme: scheme,
    scaffoldBackgroundColor: BE.bg,
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
  );

  final text = base.textTheme.apply(bodyColor: BE.text, displayColor: BE.text, fontFamily: 'Jakarta').copyWith(
        headlineLarge: BeText.display,
        headlineMedium: BeText.h1,
        headlineSmall: BeText.h2,
        titleLarge: BeText.h2.copyWith(fontSize: 18),
        titleMedium: BeText.title,
        titleSmall: BeText.title.copyWith(fontSize: 14),
        bodyLarge: BeText.body.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
        bodyMedium: BeText.body,
        bodySmall: BeText.caption,
        labelLarge: BeText.title.copyWith(fontSize: 14),
        labelMedium: BeText.caption.copyWith(fontWeight: FontWeight.w600),
        labelSmall: BeText.label,
      );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rd.md),
        borderSide: BorderSide(color: c, width: w),
      );

  return base.copyWith(
    textTheme: text,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: const AppBarTheme(
      backgroundColor: BE.bg,
      foregroundColor: BE.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      titleTextStyle: TextStyle(
          fontFamily: 'Jakarta', fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -.2, color: BE.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BE.blue,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFD5DBE6),
        disabledForegroundColor: const Color(0xFF8F98A8),
        minimumSize: const Size.fromHeight(54),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.md + 2)),
        textStyle: const TextStyle(
            fontFamily: 'Jakarta', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: .1),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BE.blue,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: Color(0xFFC9D6EE), width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.md)),
        textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: BE.blue,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.sm)),
        textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: BE.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(color: BE.faint, fontWeight: FontWeight.w500),
      labelStyle: const TextStyle(color: BE.muted, fontWeight: FontWeight.w500),
      floatingLabelStyle: const TextStyle(color: BE.blue, fontWeight: FontWeight.w700),
      errorStyle: const TextStyle(color: BE.red, fontWeight: FontWeight.w600, fontSize: 12),
      border: border(BE.border),
      enabledBorder: border(BE.border),
      focusedBorder: border(BE.blue, 1.8),
      errorBorder: border(BE.red),
      focusedErrorBorder: border(BE.red, 1.8),
      disabledBorder: border(BE.border),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.xl)),
      titleTextStyle: BeText.h2,
      contentTextStyle: BeText.body.copyWith(color: BE.muted, height: 1.5),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xFFD5DBE6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Rd.xl))),
    ),
    dividerTheme: const DividerThemeData(color: BE.border, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 4),
      iconColor: BE.muted,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: BE.blue,
      linearTrackColor: Color(0xFFE8EDF4),
      circularTrackColor: Colors.transparent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BE.blue : const Color(0xFFCBD2DE)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: BE.blue,
      unselectedLabelColor: BE.muted,
      indicatorColor: BE.blue,
      dividerColor: BE.border,
      labelStyle: TextStyle(fontFamily: 'Jakarta', fontWeight: FontWeight.w700, fontSize: 14),
      unselectedLabelStyle: TextStyle(fontFamily: 'Jakarta', fontWeight: FontWeight.w600, fontSize: 14),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x330B1222),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.md)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: BE.dark,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      contentTextStyle: const TextStyle(
          fontFamily: 'Jakarta', color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.md)),
    ),
  );
}
