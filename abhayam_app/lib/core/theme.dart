import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_popup.dart';
export 'app_popup.dart';

/// ABHAYAM brand — matches the uploaded design:
/// deep navy, trust red, warm cream, gold accent, curved dividers,
/// elder-friendly large type.
class AppColors {
  static const navy = Color(0xFF1B2A5B);
  static const navyDark = Color(0xFF14204A);
  static const red = Color(0xFFE02127);
  static const redDark = Color(0xFFB71C1C);
  static const gold = Color(0xFFF2B234);
  static const green = Color(0xFF2E7D32);
  static const cream = Color(0xFFFAF8F4);
  static const card = Colors.white;
  static const textDark = Color(0xFF22283A);
  static const textGrey = Color(0xFF6B7280);
  static const border = Color(0xFFE5E7EB);
  static const softBlue = Color(0xFFE8EEF9);
}

class AppTheme {
  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.cream,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.navy,
        primary: AppColors.navy,
        secondary: AppColors.red,
        surface: AppColors.card,
      ),
    );

    // Balanced, refined sizes — slightly more compact and sleek
    final textTheme = GoogleFonts.poppinsTextTheme(base.textTheme).copyWith(
      headlineMedium: GoogleFonts.poppins(
          fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.navy),
      titleLarge: GoogleFonts.poppins(
          fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.textDark),
      titleMedium: GoogleFonts.poppins(
          fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.textDark),
      bodyLarge: GoogleFonts.poppins(fontSize: 14.5, color: AppColors.textDark),
      bodyMedium: GoogleFonts.poppins(fontSize: 13.5, color: AppColors.textGrey),
      bodySmall: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textGrey),
      labelLarge: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w600),
    );

    return base.copyWith(
      textTheme: textTheme,
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.navy,
        selectionColor: Color(0x331B2A5B), // 20% brand navy
        selectionHandleColor: AppColors.navy,
      ),
      splashFactory: InkRipple.splashFactory,
      // Lightweight route transitions with reduced-motion support.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AbhayamPageTransitionsBuilder(),
          TargetPlatform.iOS: AbhayamPageTransitionsBuilder(),
          TargetPlatform.macOS: AbhayamPageTransitionsBuilder(),
          TargetPlatform.windows: AbhayamPageTransitionsBuilder(),
          TargetPlatform.linux: AbhayamPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AbhayamPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.poppins(
            fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.red,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle:
              GoogleFonts.poppins(fontSize: 14.5, fontWeight: FontWeight.w600),
          elevation: 1.5,
          animationDuration: const Duration(milliseconds: 140),
          enableFeedback: true,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navy,
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          side: const BorderSide(color: AppColors.border, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle:
              GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          textStyle: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hintStyle: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.textGrey),
        labelStyle: GoogleFonts.poppins(fontSize: 12, color: AppColors.textGrey),
        floatingLabelStyle: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.navy),
        errorMaxLines: 3,
        helperMaxLines: 3,
        errorStyle: GoogleFonts.poppins(fontSize: 11.5, height: 1.25, color: AppColors.red),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.navy, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1.5,
        shadowColor: Colors.black12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.red,
        unselectedItemColor: AppColors.textGrey,
        type: BottomNavigationBarType.fixed,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navy,
        contentTextStyle: GoogleFonts.poppins(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        width: 480,
      ),
    );
  }
}

class AbhayamPageTransitionsBuilder extends PageTransitionsBuilder {
  const AbhayamPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(Tween<Offset>(
          begin: const Offset(0.025, 0), end: Offset.zero)),
        child: child,
      ),
    );
  }
}
