import 'package:flutter/material.dart';

import 'app_theme_pack.dart';

class AppTheme {
  // Legacy constants preserved for backwards compatibility with existing screens/tests
  static const Color petrol = Color(0xFF0E4E54);
  static const Color petrolDeep = Color(0xFF08343A);
  static const Color petrolTint = Color(0xFFE4F2F3);
  static const Color coral = Color(0xFFE16364);
  static const Color dustyPink = Color(0xFFFCF8F7);
  static const Color burgundy = Color(0xFFB4233C);

  static const Color canvasLight = Color(0xFFF6F8F9);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color inkLight = Color(0xFF112428);
  static const Color mutedLight = Color(0xFF4D6369);
  static const Color borderLight = Color(0xFFDCE4E8);

  static const Color canvasDark = Color(0xFF0D1517);
  static const Color surfaceDark = Color(0xFF152023);
  static const Color surfaceElevatedDark = Color(0xFF1D2B2F);
  static const Color inkDark = Color(0xFFEDF4F5);
  static const Color mutedDark = Color(0xFF98AEB4);
  static const Color borderDark = Color(0xFF283A40);

  static const Color successLight = Color(0xFF147A5E);
  static const Color successDark = Color(0xFF7FD9C2);

  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static const EdgeInsets contentPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 20,
  );

  static AppThemeTokens tokensOf(BuildContext context) {
    final ext = Theme.of(context).extension<AppThemeTokens>();
    if (ext != null) return ext;
    return _paletteFor(AppThemePack.studio, Theme.of(context).brightness).tokens;
  }

  static Color successColor(BuildContext context) => tokensOf(context).success;

  static Color subtleBorder(BuildContext context) =>
      tokensOf(context).subtleBorder;

  static ThemeData get light => build(AppThemePack.studio, Brightness.light);
  static ThemeData get dark => build(AppThemePack.studio, Brightness.dark);

  static ThemeData build(AppThemePack pack, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final spec = _paletteFor(pack, brightness);

    final colors = ColorScheme.fromSeed(
      seedColor: spec.seed,
      brightness: brightness,
      primary: spec.primary,
      onPrimary: spec.onPrimary,
      primaryContainer: spec.primaryContainer,
      onPrimaryContainer: spec.onPrimaryContainer,
      secondary: spec.secondary,
      onSecondary: spec.onSecondary,
      secondaryContainer: spec.secondaryContainer,
      onSecondaryContainer: spec.onSecondaryContainer,
      tertiary: spec.tertiary,
      onTertiary: spec.onTertiary,
      tertiaryContainer: spec.tertiaryContainer,
      onTertiaryContainer: spec.onTertiaryContainer,
      error: spec.tokens.danger,
      onError: dark ? const Color(0xFF3E0A16) : Colors.white,
      errorContainer: dark ? const Color(0xFF4D1A26) : const Color(0xFFFDE8EC),
      onErrorContainer: dark ? const Color(0xFFFFD8DF) : const Color(0xFF7A1428),
      surface: spec.canvas,
      onSurface: spec.ink,
      onSurfaceVariant: spec.muted,
      surfaceContainerLowest: spec.surface,
      surfaceContainerLow: spec.surface,
      surfaceContainer: spec.surfaceElevated,
      surfaceContainerHigh: spec.surfaceHigh,
      surfaceContainerHighest: spec.surfaceHighest,
      outline: spec.outline,
      outlineVariant: spec.tokens.subtleBorder,
    );

    const controlRadius = BorderRadius.all(Radius.circular(10));
    const cardRadius = BorderRadius.all(Radius.circular(12));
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
        .apply(bodyColor: spec.ink, displayColor: spec.ink);

    final border = spec.tokens.subtleBorder;

    return ThemeData(
      useMaterial3: true,
      splashFactory: InkRipple.splashFactory,
      colorScheme: colors,
      scaffoldBackgroundColor: spec.canvas,
      textTheme: textTheme,
      extensions: [spec.tokens],
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        backgroundColor: spec.surface,
        foregroundColor: spec.ink,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: spec.ink,
        ),
        iconTheme: IconThemeData(color: spec.ink),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: spec.surface,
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
        iconColor: spec.muted,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: spec.ink,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(color: spec.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: spec.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: spec.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: spec.ink),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: spec.muted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? spec.ink : spec.tokens.heroEnd,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: dark ? spec.canvas : Colors.white,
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
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: dark ? spec.surfaceElevated : spec.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        labelStyle: TextStyle(color: spec.muted, fontWeight: FontWeight.w500),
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

  static _ThemeSpec _paletteFor(AppThemePack pack, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (pack) {
      // Theme 1 (1A): Petrol-Teal & Bright Cyan derived from Card 1 of Option 1A
      AppThemePack.studio => dark
          ? const _ThemeSpec(
              seed: Color(0xFF0B6B70),
              primary: Color(0xFF3CE0D5),
              onPrimary: Color(0xFF042629),
              primaryContainer: Color(0xFF0E3E42),
              onPrimaryContainer: Color(0xFFCFFAF6),
              secondary: Color(0xFF5CEBE0),
              onSecondary: Color(0xFF04292B),
              secondaryContainer: Color(0xFF103A3D),
              onSecondaryContainer: Color(0xFFD8FBF8),
              tertiary: Color(0xFFE8A44E),
              onTertiary: Color(0xFF361F05),
              tertiaryContainer: Color(0xFF472D0D),
              onTertiaryContainer: Color(0xFFFFE5C2),
              canvas: Color(0xFF071416),
              surface: Color(0xFF0E2023),
              surfaceElevated: Color(0xFF152C30),
              surfaceHigh: Color(0xFF1C363B),
              surfaceHighest: Color(0xFF234248),
              ink: Color(0xFFEBF9F8),
              muted: Color(0xFF90B4B6),
              outline: Color(0xFF3F666A),
              tokens: AppThemeTokens(
                pack: AppThemePack.studio,
                heroStart: Color(0xFF0C5E64),
                heroEnd: Color(0xFF073136),
                heroAccentPrimary: Color(0xFF3CE0D5),
                heroAccentSecondary: Color(0xFF8BF2EA),
                qrEyeColor: Color(0xFF0B5B61),
                qrDataColor: Color(0xFF092224),
                wordmarkAccent: Color(0xFF3CE0D5),
                success: Color(0xFF6EE7B7),
                danger: Color(0xFFF48A9B),
                badgeBackground: Color(0xFF14949A),
                subtleBorder: Color(0xFF1E393D),
              ),
            )
          : const _ThemeSpec(
              seed: Color(0xFF0B6B70),
              primary: Color(0xFF0B6B70),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFD6F6F4),
              onPrimaryContainer: Color(0xFF07464A),
              secondary: Color(0xFF16A3A8),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFE0F9F7),
              onSecondaryContainer: Color(0xFF095156),
              tertiary: Color(0xFFD48126),
              onTertiary: Colors.white,
              tertiaryContainer: Color(0xFFFEF0DC),
              onTertiaryContainer: Color(0xFF6E3F0A),
              canvas: Color(0xFFEEF7F7),
              surface: Color(0xFFFFFFFF),
              surfaceElevated: Color(0xFFE1F1F1),
              surfaceHigh: Color(0xFFD6EAEB),
              surfaceHighest: Color(0xFFC9E2E3),
              ink: Color(0xFF0B2224),
              muted: Color(0xFF466669),
              outline: Color(0xFF87A8AB),
              tokens: AppThemeTokens(
                pack: AppThemePack.studio,
                heroStart: Color(0xFF0D666B),
                heroEnd: Color(0xFF08393E),
                heroAccentPrimary: Color(0xFF2EDBD0),
                heroAccentSecondary: Color(0xFF8BF0E8),
                qrEyeColor: Color(0xFF0B5B61),
                qrDataColor: Color(0xFF0B2224),
                wordmarkAccent: Color(0xFF1AB8B4),
                success: Color(0xFF137A58),
                danger: Color(0xFFB91C3C),
                badgeBackground: Color(0xFF0B6B70),
                subtleBorder: Color(0xFFCEE2E2),
              ),
            ),
      // Theme 2 (2A): Neutral 60-30-10 Multi-Color Contrast
      // 60% Warm Neutral Alabaster · 30% Deep Midnight Navy · 10% Sunny Gold & Soft Blush
      AppThemePack.coastal => dark
          ? const _ThemeSpec(
              seed: Color(0xFF0E3847),
              primary: Color(0xFF66C7D4),
              onPrimary: Color(0xFF06232D),
              primaryContainer: Color(0xFF133A48),
              onPrimaryContainer: Color(0xFFD4F3F7),
              secondary: Color(0xFFF5C84B),
              onSecondary: Color(0xFF3A2B04),
              secondaryContainer: Color(0xFF3E3212),
              onSecondaryContainer: Color(0xFFFFF0BF),
              tertiary: Color(0xFFF7CAD3),
              onTertiary: Color(0xFF4A1B27),
              tertiaryContainer: Color(0xFF472530),
              onTertiaryContainer: Color(0xFFFDE4EA),
              canvas: Color(0xFF0A1419),
              surface: Color(0xFF112028),
              surfaceElevated: Color(0xFF192D38),
              surfaceHigh: Color(0xFF213845),
              surfaceHighest: Color(0xFF294452),
              ink: Color(0xFFF3F6F7),
              muted: Color(0xFF9BB0BA),
              outline: Color(0xFF4A6472),
              tokens: AppThemeTokens(
                pack: AppThemePack.coastal,
                heroStart: Color(0xFF134457),
                heroEnd: Color(0xFF0A2632),
                heroAccentPrimary: Color(0xFFF5C84B),
                heroAccentSecondary: Color(0xFFF7CAD3),
                qrEyeColor: Color(0xFF0E3847),
                qrDataColor: Color(0xFF0D2029),
                wordmarkAccent: Color(0xFFF5C84B),
                success: Color(0xFF6EE7B7),
                danger: Color(0xFFF48CA0),
                badgeBackground: Color(0xFFD9A320),
                subtleBorder: Color(0xFF213742),
              ),
            )
          : const _ThemeSpec(
              seed: Color(0xFF0E3847),
              primary: Color(0xFF0E3847),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFDFEDF2),
              onPrimaryContainer: Color(0xFF0B2C38),
              secondary: Color(0xFFD19A1A),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFFEF3CD),
              onSecondaryContainer: Color(0xFF5C4006),
              tertiary: Color(0xFFC9687B),
              onTertiary: Colors.white,
              tertiaryContainer: Color(0xFFFCE5EA),
              onTertiaryContainer: Color(0xFF6B2434),
              canvas: Color(0xFFF6F4EF),
              surface: Color(0xFFFFFFFF),
              surfaceElevated: Color(0xFFECEAE2),
              surfaceHigh: Color(0xFFE4E0D6),
              surfaceHighest: Color(0xFFDAD5C9),
              ink: Color(0xFF12232C),
              muted: Color(0xFF52636D),
              outline: Color(0xFF95A3AC),
              tokens: AppThemeTokens(
                pack: AppThemePack.coastal,
                heroStart: Color(0xFF134457),
                heroEnd: Color(0xFF0B2A36),
                heroAccentPrimary: Color(0xFFF5C84B),
                heroAccentSecondary: Color(0xFFF7CAD3),
                qrEyeColor: Color(0xFF0E3847),
                qrDataColor: Color(0xFF12232C),
                wordmarkAccent: Color(0xFFD9A320),
                success: Color(0xFF177A62),
                danger: Color(0xFFB92B45),
                badgeBackground: Color(0xFFD49A1A),
                subtleBorder: Color(0xFFE2DDD3),
              ),
            ),
      // Theme 4 (4B): Feminine Coral-Rose + Prominent Sunny Warm Yellow + Subtle Espresso Touch
      AppThemePack.coral => dark
          ? const _ThemeSpec(
              seed: Color(0xFFD6505D),
              primary: Color(0xFFF48C96),
              onPrimary: Color(0xFF471219),
              primaryContainer: Color(0xFF4D1E26),
              onPrimaryContainer: Color(0xFFFFDCE0),
              secondary: Color(0xFFF7C84E),
              onSecondary: Color(0xFF3E2904),
              secondaryContainer: Color(0xFF463412),
              onSecondaryContainer: Color(0xFFFFF0C2),
              tertiary: Color(0xFFD9B4A0),
              onTertiary: Color(0xFF361E11),
              tertiaryContainer: Color(0xFF42281A),
              onTertiaryContainer: Color(0xFFF7E2D6),
              canvas: Color(0xFF191010),
              surface: Color(0xFF251818),
              surfaceElevated: Color(0xFF322121),
              surfaceHigh: Color(0xFF3D2828),
              surfaceHighest: Color(0xFF483030),
              ink: Color(0xFFFDF3F1),
              muted: Color(0xFFC4A19C),
              outline: Color(0xFF7D5C58),
              tokens: AppThemeTokens(
                pack: AppThemePack.coral,
                heroStart: Color(0xFFB43F4D),
                heroEnd: Color(0xFF7D2532),
                heroAccentPrimary: Color(0xFFF7C84E),
                heroAccentSecondary: Color(0xFFFBDCD6),
                qrEyeColor: Color(0xFF4A2B18),
                qrDataColor: Color(0xFF2D1715),
                wordmarkAccent: Color(0xFFF7C84E),
                success: Color(0xFF7FD9B8),
                danger: Color(0xFFF68CA0),
                badgeBackground: Color(0xFFD6505D),
                subtleBorder: Color(0xFF402B2B),
              ),
            )
          : const _ThemeSpec(
              seed: Color(0xFFD6505D),
              primary: Color(0xFFD6505D),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFFDE4E6),
              onPrimaryContainer: Color(0xFF7D222D),
              secondary: Color(0xFFD69A18),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFFEF0C7),
              onSecondaryContainer: Color(0xFF4A2B18),
              tertiary: Color(0xFF4A2B18),
              onTertiary: Colors.white,
              tertiaryContainer: Color(0xFFF5E7DF),
              onTertiaryContainer: Color(0xFF4A2B18),
              canvas: Color(0xFFFDF6F3),
              surface: Color(0xFFFFFFFF),
              surfaceElevated: Color(0xFFF9EAE4),
              surfaceHigh: Color(0xFFF4DFD8),
              surfaceHighest: Color(0xFFEED3CA),
              ink: Color(0xFF2D1715),
              muted: Color(0xFF785652),
              outline: Color(0xFFC49E98),
              tokens: AppThemeTokens(
                pack: AppThemePack.coral,
                heroStart: Color(0xFFDC5B67),
                heroEnd: Color(0xFFA83544),
                heroAccentPrimary: Color(0xFFF7C84E),
                heroAccentSecondary: Color(0xFFFBE5DE),
                qrEyeColor: Color(0xFF4A2B18),
                qrDataColor: Color(0xFF2D1715),
                wordmarkAccent: Color(0xFFE5AD25),
                success: Color(0xFF1B7A58),
                danger: Color(0xFFA81E38),
                badgeBackground: Color(0xFFD6505D),
                subtleBorder: Color(0xFFF0DDD6),
              ),
            ),
      AppThemePack.terracotta => dark
          ? const _ThemeSpec(
              seed: Color(0xFFD67F4E),
              primary: Color(0xFFE79A6F),
              onPrimary: Color(0xFF3D1D0A),
              primaryContainer: Color(0xFF4A2A17),
              onPrimaryContainer: Color(0xFFFFDFCD),
              secondary: Color(0xFFF0C29F),
              onSecondary: Color(0xFF3A2312),
              secondaryContainer: Color(0xFF3E291A),
              onSecondaryContainer: Color(0xFFFCE4D2),
              tertiary: Color(0xFF9AC5A8),
              onTertiary: Color(0xFF122C1D),
              tertiaryContainer: Color(0xFF1D3828),
              onTertiaryContainer: Color(0xFFD4EEDD),
              canvas: Color(0xFF15100D),
              surface: Color(0xFF201813),
              surfaceElevated: Color(0xFF2B211A),
              surfaceHigh: Color(0xFF342820),
              surfaceHighest: Color(0xFF3E3027),
              ink: Color(0xFFF7EFE9),
              muted: Color(0xFFBCA698),
              outline: Color(0xFF745F52),
              tokens: AppThemeTokens(
                pack: AppThemePack.terracotta,
                heroStart: Color(0xFF63422D),
                heroEnd: Color(0xFF3C2618),
                heroAccentPrimary: Color(0xFFD67F4E),
                heroAccentSecondary: Color(0xFFF8D8C1),
                qrEyeColor: Color(0xFF5C3E2B),
                qrDataColor: Color(0xFF241A15),
                wordmarkAccent: Color(0xFFD67F4E),
                success: Color(0xFF7FD9B5),
                danger: Color(0xFFF28B9A),
                badgeBackground: Color(0xFFD67F4E),
                subtleBorder: Color(0xFF3A2D25),
              ),
            )
          : const _ThemeSpec(
              seed: Color(0xFF5C3E2B),
              primary: Color(0xFF5C3E2B),
              onPrimary: Colors.white,
              primaryContainer: Color(0xFFF8E6D8),
              onPrimaryContainer: Color(0xFF4D2D19),
              secondary: Color(0xFFC46D3B),
              onSecondary: Colors.white,
              secondaryContainer: Color(0xFFFCEEE3),
              onSecondaryContainer: Color(0xFF5C331A),
              tertiary: Color(0xFF3B6E52),
              onTertiary: Colors.white,
              tertiaryContainer: Color(0xFFE5F2EB),
              onTertiaryContainer: Color(0xFF1B452F),
              canvas: Color(0xFFF6EFE8),
              surface: Color(0xFFFFFFFF),
              surfaceElevated: Color(0xFFEEE3D7),
              surfaceHigh: Color(0xFFE7D9CB),
              surfaceHighest: Color(0xFFDED0C0),
              ink: Color(0xFF241A15),
              muted: Color(0xFF6D574A),
              outline: Color(0xFFB39B8D),
              tokens: AppThemeTokens(
                pack: AppThemePack.terracotta,
                heroStart: Color(0xFF65432E),
                heroEnd: Color(0xFF422A1B),
                heroAccentPrimary: Color(0xFFD67F4E),
                heroAccentSecondary: Color(0xFFF8D8C1),
                qrEyeColor: Color(0xFF5C3E2B),
                qrDataColor: Color(0xFF241A15),
                wordmarkAccent: Color(0xFFD67F4E),
                success: Color(0xFF1C7856),
                danger: Color(0xFFA62639),
                badgeBackground: Color(0xFFD67F4E),
                subtleBorder: Color(0xFFE8DACD),
              ),
            ),
    };
  }
}

class _ThemeSpec {
  const _ThemeSpec({
    required this.seed,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceHigh,
    required this.surfaceHighest,
    required this.ink,
    required this.muted,
    required this.outline,
    required this.tokens,
  });

  final Color seed;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color onTertiary;
  final Color tertiaryContainer;
  final Color onTertiaryContainer;
  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceHigh;
  final Color surfaceHighest;
  final Color ink;
  final Color muted;
  final Color outline;
  final AppThemeTokens tokens;
}
