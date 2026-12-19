import 'package:flutter/material.dart';

/// The four user-approved visual worlds synchronized between Flutter and Web.
enum AppThemePack {
  studio(
    id: 'studio',
    arabicName: 'الفيروزي',
    arabicSubtitle: '',
    previewColors: [
      Color(0xFF0B6B70),
      Color(0xFF2EDBD0),
      Color(0xFFE89738),
      Color(0xFFEEF7F7),
    ],
  ),
  coastal(
    id: 'coastal',
    arabicName: 'المحايد',
    arabicSubtitle: '',
    previewColors: [
      Color(0xFF0E3847),
      Color(0xFFF5C84B),
      Color(0xFFF7CAD3),
      Color(0xFFF6F4EF),
    ],
  ),
  coral(
    id: 'coral',
    arabicName: 'المرجاني',
    arabicSubtitle: '',
    previewColors: [
      Color(0xFFD6505D),
      Color(0xFFF7C84E),
      Color(0xFF4A2B18),
      Color(0xFFFDF6F3),
    ],
  ),
  terracotta(
    id: 'terracotta',
    arabicName: 'التراكوتا',
    arabicSubtitle: '',
    previewColors: [
      Color(0xFF5C3E2B),
      Color(0xFFD67F4E),
      Color(0xFFF8D8C1),
      Color(0xFFF6EFE8),
    ],
  );

  const AppThemePack({
    required this.id,
    required this.arabicName,
    required this.arabicSubtitle,
    required this.previewColors,
  });

  final String id;
  final String arabicName;
  final String arabicSubtitle;
  final List<Color> previewColors;

  /// Full-bleed hero / create-lecture button artwork asset for this pack.
  String get heroAssetPath => 'assets/theme_art/hero_$id.jpg';

  /// Full-bleed QR card background asset for [variant] (0..3).
  String qrCardAssetPath(int variant) =>
      'assets/theme_art/${id}_${((variant % 4) + 4) % 4}.jpg';

  static AppThemePack fromId(String? raw) => switch (raw) {
    'coastal' => AppThemePack.coastal,
    'coral' => AppThemePack.coral,
    'terracotta' => AppThemePack.terracotta,
    _ => AppThemePack.studio,
  };
}

/// Semantic visual tokens attached to [ThemeData] for the active [AppThemePack].
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.pack,
    required this.heroStart,
    required this.heroEnd,
    required this.heroAccentPrimary,
    required this.heroAccentSecondary,
    required this.qrEyeColor,
    required this.qrDataColor,
    required this.wordmarkAccent,
    required this.success,
    required this.danger,
    required this.badgeBackground,
    required this.subtleBorder,
  });

  final AppThemePack pack;
  final Color heroStart;
  final Color heroEnd;
  final Color heroAccentPrimary;
  final Color heroAccentSecondary;
  final Color qrEyeColor;
  final Color qrDataColor;
  final Color wordmarkAccent;
  final Color success;
  final Color danger;
  final Color badgeBackground;
  final Color subtleBorder;

  @override
  AppThemeTokens copyWith({
    AppThemePack? pack,
    Color? heroStart,
    Color? heroEnd,
    Color? heroAccentPrimary,
    Color? heroAccentSecondary,
    Color? qrEyeColor,
    Color? qrDataColor,
    Color? wordmarkAccent,
    Color? success,
    Color? danger,
    Color? badgeBackground,
    Color? subtleBorder,
  }) => AppThemeTokens(
    pack: pack ?? this.pack,
    heroStart: heroStart ?? this.heroStart,
    heroEnd: heroEnd ?? this.heroEnd,
    heroAccentPrimary: heroAccentPrimary ?? this.heroAccentPrimary,
    heroAccentSecondary: heroAccentSecondary ?? this.heroAccentSecondary,
    qrEyeColor: qrEyeColor ?? this.qrEyeColor,
    qrDataColor: qrDataColor ?? this.qrDataColor,
    wordmarkAccent: wordmarkAccent ?? this.wordmarkAccent,
    success: success ?? this.success,
    danger: danger ?? this.danger,
    badgeBackground: badgeBackground ?? this.badgeBackground,
    subtleBorder: subtleBorder ?? this.subtleBorder,
  );

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      pack: t < 0.5 ? pack : other.pack,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      heroAccentPrimary: Color.lerp(heroAccentPrimary, other.heroAccentPrimary, t)!,
      heroAccentSecondary: Color.lerp(heroAccentSecondary, other.heroAccentSecondary, t)!,
      qrEyeColor: Color.lerp(qrEyeColor, other.qrEyeColor, t)!,
      qrDataColor: Color.lerp(qrDataColor, other.qrDataColor, t)!,
      wordmarkAccent: Color.lerp(wordmarkAccent, other.wordmarkAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      badgeBackground: Color.lerp(badgeBackground, other.badgeBackground, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
    );
  }
}
