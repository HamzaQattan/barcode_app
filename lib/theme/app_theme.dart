import 'package:flutter/material.dart';

class AppTheme {
  static const Color petrol = Color(0xFF14566A);
  static const Color petrolDeep = Color(0xFF0C3A48);
  static const Color petrolTint = Color(0xFFE6F1F4);
  static const Color coral = Color(0xFFA44945);
  static const Color dustyPink = Color(0xFFF7F0F0);
  static const Color burgundy = Color(0xFF821F43);

  static const Color canvasLight = Color(0xFFF4F6F7);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color inkLight = Color(0xFF10242B);
  static const Color mutedLight = Color(0xFF4F646C);
  static const Color borderLight = Color(0xFFDCE4E8);

  static const Color canvasDark = Color(0xFF0E161B);
  static const Color surfaceDark = Color(0xFF16222A);
  static const Color surfaceElevatedDark = Color(0xFF1E2D37);
  static const Color inkDark = Color(0xFFECF3F5);
  static const Color mutedDark = Color(0xFF9EB3BC);
  static const Color borderDark = Color(0xFF283A46);

  static const Color successLight = Color(0xFF156956);
  static const Color successDark = Color(0xFF7FD9C2);

  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static const EdgeInsets contentPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 20,
  );

  static Color successColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? successDark
          : successLight;

  static Color subtleBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? borderDark
          : borderLight;

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final canvas = dark ? canvasDark : canvasLight;
    final cardSurface = dark ? surfaceDark : surfaceLight;
    final elevatedSurface = dark ? surfaceElevatedDark : const Color(0xFFF0F4F6);
    final border = dark ? borderDark : borderLight;
    final ink = dark ? inkDark : inkLight;
    final muted = dark ? mutedDark : mutedLight;

    final colors = ColorScheme.fromSeed(
      seedColor: petrol,
      brightness: brightness,
      primary: dark ? const Color(0xFF8EC5D4) : petrol,
      onPrimary: dark ? const Color(0xFF0A2A34) : Colors.white,
      primaryContainer: dark ? const Color(0xFF1C3C47) : petrolTint,
      onPrimaryContainer: dark
          ? const Color(0xFFD8EEF4)
          : const Color(0xFF103845),
      secondary: dark ? const Color(0xFFECAFA9) : coral,
      onSecondary: dark ? const Color(0xFF471F1D) : Colors.white,
      secondaryContainer: dark
          ? const Color(0xFF4C2B29)
          : const Color(0xFFF6E3E1),
      onSecondaryContainer: dark
          ? const Color(0xFFF9DFDC)
          : const Color(0xFF5A2522),
      tertiary: dark ? const Color(0xFFE7B3C5) : burgundy,
      onTertiary: dark ? const Color(0xFF4A1026) : Colors.white,
      tertiaryContainer: dark
          ? const Color(0xFF4D1E30)
          : const Color(0xFFF5E0E8),
      onTertiaryContainer: dark
          ? const Color(0xFFF8DCE6)
          : const Color(0xFF5D1430),
      surface: canvas,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerLowest: cardSurface,
      surfaceContainerLow: cardSurface,
      surfaceContainer: elevatedSurface,
      surfaceContainerHigh: dark
          ? const Color(0xFF233440)
          : const Color(0xFFE8EEF1),
      surfaceContainerHighest: dark
          ? const Color(0xFF2B3E4B)
          : const Color(0xFFDFE7EB),
      outline: dark ? const Color(0xFF4E6573) : const Color(0xFF94A7B0),
      outlineVariant: border,
    );

    const controlRadius = BorderRadius.all(Radius.circular(14));
    const cardRadius = BorderRadius.all(Radius.circular(18));
    const buttonShape = RoundedRectangleBorder(borderRadius: controlRadius);

    final baseText = ThemeData(brightness: brightness).textTheme;
    final textTheme = baseText
        .copyWith(
          headlineMedium: baseText.headlineMedium?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.25,
            letterSpacing: -0.4,
          ),
          headlineSmall: baseText.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            height: 1.3,
            letterSpacing: -0.2,
          ),
          titleLarge: baseText.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
          titleMedium: baseText.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
          titleSmall: baseText.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
          bodyLarge: baseText.bodyLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            height: 1.45,
          ),
          bodyMedium: baseText.bodyMedium?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
          bodySmall: baseText.bodySmall?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            height: 1.4,
          ),
          labelLarge: baseText.labelLarge?.copyWith(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
          labelMedium: baseText.labelMedium?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        )
        .apply(bodyColor: ink, displayColor: ink);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: canvas,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        backgroundColor: canvas,
        foregroundColor: ink,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        iconTheme: IconThemeData(color: ink),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: cardRadius,
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: border),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: ink),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: muted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFFE7F1F4) : const Color(0xFF14272F),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: dark ? const Color(0xFF0E1D23) : Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: controlRadius),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: buttonShape,
          side: BorderSide(color: border, width: 1.25),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: dark ? surfaceElevatedDark : surfaceLight,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        labelStyle: TextStyle(color: muted, fontWeight: FontWeight.w500),
        floatingLabelStyle: TextStyle(
          color: colors.primary,
          fontWeight: FontWeight.w700,
        ),
        border: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide(color: colors.error, width: 1.8),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        circularTrackColor: colors.primaryContainer,
      ),
    );
  }
}
