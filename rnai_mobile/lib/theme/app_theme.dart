import 'package:flutter/material.dart';

/// ชุดสีมาตรฐานกลาง (Unified Design Tokens) โทนเขียว–ทอง มสธ.
/// ใช้ค่าเดียวกับ WebApp (rnai_cli/static/stou-theme.css)
class AppColors {
  // Brand: STOU Green + Gold
  static const Color green900 = Color(0xFF08391F);
  static const Color green800 = Color(0xFF0B4727);
  static const Color green700 = Color(0xFF0F5B32);
  static const Color green600 = Color(0xFF13703E);
  static const Color goldBright = Color(0xFFC9A227);
  static const Color onGold = Color(0xFF2A1F00);

  static const Color primary = green700;
  static const Color primaryDark = Color(0xFF7FD3A2);
  static const Color gold = Color(0xFFA9821A);
  static const Color goldDark = Color(0xFFE3C15A);
  static const Color accent = Color(0xFF9A7314);
  static const Color accentDark = Color(0xFFE3C15A);
  static const Color ok = Color(0xFF1B7A44);
  static const Color okDark = Color(0xFF74D29C);

  // Surfaces & Lines
  static const Color lightBg = Color(0xFFF4F6F1);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightLine = Color(0xFFDCE4DA);
  static const Color lightInk = Color(0xFF15201A);
  static const Color lightSub = Color(0xFF56635B);

  static const Color darkBg = Color(0xFF0C130F);
  static const Color darkCard = Color(0xFF132019);
  static const Color darkLine = Color(0xFF22352A);
  static const Color darkInk = Color(0xFFECF3EE);
  static const Color darkSub = Color(0xFF9EB0A5);

  static const Color tint = Color(0xFFFBF4DF); // ทองอ่อน
  static const Color greenTint = Color(0xFFE7F2EA);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [green900, green700, green600],
  );
  static const LinearGradient headerGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF061C10), Color(0xFF0A2E1A), Color(0xFF0D3A21)],
  );
}

class AppTheme {
  static const Color brandInk = AppColors.primary;
  static const Color brandAccent = AppColors.accent;
  static const Color brandTint = AppColors.tint;
  static const Color darkBg = AppColors.darkBg;
  static const Color darkCard = AppColors.darkCard;
  static const Color lightBg = AppColors.lightBg;
  static const Color lightCard = AppColors.lightCard;

  static const List<String> thaiFontFallbacks = [
    'Noto Sans Thai',
    'Sarabun',
    'Thonburi',
    'Sukhumvit Set',
    'PingFang SC',
    'Helvetica Neue',
    'Apple Color Emoji',
  ];

  static ThemeData lightTheme = _build(
    brightness: Brightness.light,
    primary: AppColors.primary,
    secondary: AppColors.accent,
    tertiary: AppColors.ok,
    bg: AppColors.lightBg,
    card: AppColors.lightCard,
    ink: AppColors.lightInk,
    sub: AppColors.lightSub,
    line: AppColors.lightLine,
    indicator: AppColors.greenTint,
  );

  static ThemeData darkTheme = _build(
    brightness: Brightness.dark,
    primary: AppColors.primaryDark,
    secondary: AppColors.accentDark,
    tertiary: AppColors.okDark,
    bg: AppColors.darkBg,
    card: AppColors.darkCard,
    ink: AppColors.darkInk,
    sub: AppColors.darkSub,
    line: AppColors.darkLine,
    indicator: const Color(0xFF16291E),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color secondary,
    required Color tertiary,
    required Color bg,
    required Color card,
    required Color ink,
    required Color sub,
    required Color line,
    required Color indicator,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green700,
      brightness: brightness,
      primary: primary,
      secondary: secondary,
      tertiary: tertiary,
      surface: card,
      onSurface: ink,
      onSurfaceVariant: sub,
      outlineVariant: line,
    );

    final baseText = ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: ink,
          displayColor: ink,
          fontFamilyFallback: thaiFontFallbacks,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamilyFallback: thaiFontFallbacks,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: baseText.copyWith(
        bodyLarge: baseText.bodyLarge?.copyWith(fontSize: 14.5, height: 1.55),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 14, height: 1.55),
        bodySmall: baseText.bodySmall?.copyWith(fontSize: 12.5, height: 1.45, color: sub),
        titleMedium: baseText.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w700, height: 1.4),
        labelLarge: baseText.labelLarge?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.green800,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: thaiFontFallbacks,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: line, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: indicator,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(size: 24, color: selected ? primary : sub);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : sub,
            fontFamilyFallback: thaiFontFallbacks,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: AppColors.goldBright,
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        labelStyle: TextStyle(fontSize: 13, color: ink, fontFamilyFallback: thaiFontFallbacks),
        secondaryLabelStyle: const TextStyle(
          fontSize: 13,
          color: AppColors.onGold,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: thaiFontFallbacks,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: brightness == Brightness.dark ? AppColors.green900 : Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFamilyFallback: thaiFontFallbacks),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.goldBright,
          foregroundColor: AppColors.onGold,
          minimumSize: const Size(48, 48),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 44),
          side: BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.goldBright,
        foregroundColor: AppColors.onGold,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.goldBright : card),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.onGold : ink),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: sub, fontSize: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.goldBright, width: 2),
        ),
      ),
    );
  }
}
