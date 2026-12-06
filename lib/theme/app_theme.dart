import 'package:flutter/material.dart';

class AppTheme {
  static const Color petrol = Color(0xFF14566A);
  static const Color coral = Color(0xFFA44945);
  static const Color dustyPink = Color(0xFFF7F0F0);
  static const Color burgundy = Color(0xFF821F43);
  static const EdgeInsets contentPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 24,
  );

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(
      seedColor: petrol,
      brightness: brightness,
      primary: dark ? const Color(0xFFA6CDD7) : petrol,
      onPrimary: dark ? const Color(0xFF102E38) : Colors.white,
      primaryContainer: dark
          ? const Color(0xFF23434D)
          : const Color(0xFFDCEEF2),
      onPrimaryContainer: dark
          ? const Color(0xFFDCEEF2)
          : const Color(0xFF173944),
      secondary: dark ? const Color(0xFFF0BBB8) : coral,
      onSecondary: dark ? const Color(0xFF4A2523) : Colors.white,
      secondaryContainer: dark
          ? const Color(0xFF563533)
          : const Color(0xFFF5DDDB),
      onSecondaryContainer: dark
          ? const Color(0xFFF5DDDB)
          : const Color(0xFF542B28),
      surface: dark ? const Color(0xFF1A202A) : dustyPink,
    );
    const radius = BorderRadius.all(Radius.circular(14));
    const buttonShape = RoundedRectangleBorder(borderRadius: radius);

    return ThemeData(
      colorScheme: colors,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: buttonShape,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: const OutlineInputBorder(borderRadius: radius),
      ),
    );
  }
}
