import 'package:flutter/material.dart';

/// Shared color choices for text placed directly on a photo/video —
/// used by both the story text editor and the post text-on-photo editor.
const List<Color> kTextOverlayColors = [
  Colors.white,
  Colors.black,
  Color(0xFF7C3AED), // AppColors.primaryPurple
  Colors.redAccent,
  Colors.amber,
  Colors.lightBlueAccent,
  Colors.greenAccent,
];

class AppColors {
  // Brand colors — stay constant across light & dark themes.
  static const Color primaryPurple = Color(0xFF7C3AED);
  static const Color deepPurple = Color(0xFF5B21B6);
  static const Color accentPurple = Color(0xFF9D5CFF);

  // Light theme surfaces/text.
  static const Color lightPurple = Color(0xFFEDE4FF);
  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFAF8FF);
  static const Color textDark = Color(0xFF1F1B24);
  static const Color textMuted = Color(0xFF8A8394);

  // Dark theme surfaces/text.
  static const Color darkBackground = Color(0xFF15121C);
  static const Color darkSurface = Color(0xFF1E1A28);
  static const Color darkTint = Color(0xFF352A4D);
  static const Color darkCard = Color(0xFF241F31);
  static const Color darkTextLight = Color(0xFFF1EEF7);
  static const Color darkTextMuted = Color(0xFFA79FB3);
}

/// Semantic, theme-aware colors. Access via `context.palette` instead of
/// reaching for [AppColors] fields directly so screens automatically
/// follow the active light/dark theme.
class AppPalette extends ThemeExtension<AppPalette> {
  final Color card; // card/sheet/scaffold-like surface that used to be flat white
  final Color tint; // soft purple tint used for avatar backgrounds, chips, placeholders
  final Color textPrimary;
  final Color textMuted;

  const AppPalette({
    required this.card,
    required this.tint,
    required this.textPrimary,
    required this.textMuted,
  });

  static const light = AppPalette(
    card: AppColors.background,
    tint: AppColors.lightPurple,
    textPrimary: AppColors.textDark,
    textMuted: AppColors.textMuted,
  );

  static const dark = AppPalette(
    card: AppColors.darkCard,
    tint: AppColors.darkTint,
    textPrimary: AppColors.darkTextLight,
    textMuted: AppColors.darkTextMuted,
  );

  @override
  AppPalette copyWith({Color? card, Color? tint, Color? textPrimary, Color? textMuted}) {
    return AppPalette(
      card: card ?? this.card,
      tint: tint ?? this.tint,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      card: Color.lerp(card, other.card, t)!,
      tint: Color.lerp(tint, other.tint, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryPurple,
        primary: AppColors.primaryPurple,
        secondary: AppColors.accentPurple,
        surface: AppColors.surface,
        brightness: Brightness.light,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.primaryPurple,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.background,
        selectedItemColor: AppColors.primaryPurple,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryPurple,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightPurple.withOpacity(0.4),
        contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryPurple, width: 1.5),
        ),
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(color: AppColors.textDark, fontWeight: FontWeight.bold),
        bodyMedium: TextStyle(color: AppColors.textDark),
        bodySmall: TextStyle(color: AppColors.textMuted),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFFE6E1EE)),
      extensions: const [AppPalette.light],
    );
  }

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryPurple,
        primary: AppColors.accentPurple,
        secondary: AppColors.accentPurple,
        surface: AppColors.darkSurface,
        brightness: Brightness.dark,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextLight,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.accentPurple,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.darkBackground,
        selectedItemColor: AppColors.accentPurple,
        unselectedItemColor: AppColors.darkTextMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryPurple,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkTint.withOpacity(0.5),
        contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.accentPurple, width: 1.5),
        ),
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(color: AppColors.darkTextLight, fontWeight: FontWeight.bold),
        bodyMedium: TextStyle(color: AppColors.darkTextLight),
        bodySmall: TextStyle(color: AppColors.darkTextMuted),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFF34304A)),
      extensions: const [AppPalette.dark],
    );
  }
}
