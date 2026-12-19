import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_theme_pack.dart';
import '../theme/theme_controller.dart';
import 'elastic_liquid_refresh.dart';
import 'qr_card_art.dart';

/// Standardized AppBar keeping the wordmark fixed as `barcode` on every screen.
AppBar barcodeAppBar({
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  bool automaticallyImplyLeading = true,
  Color? backgroundColor,
  Color? foregroundColor,
}) => AppBar(
  centerTitle: true,
  leading: leading,
  automaticallyImplyLeading: automaticallyImplyLeading,
  backgroundColor: backgroundColor,
  foregroundColor: foregroundColor,
  title: _BarcodeWordmark(
    foregroundColor: foregroundColor,
    onDarkBrand: backgroundColor != null,
  ),
  actions: actions,
  bottom: bottom,
);

/// Standalone `barcode` wordmark widget for floating auth headers and chrome.
Widget barcodeWordmark({
  Color? foregroundColor,
  bool onDarkBrand = false,
}) => _BarcodeWordmark(
  foregroundColor: foregroundColor,
  onDarkBrand: onDarkBrand,
);

class _BarcodeWordmark extends StatelessWidget {
  const _BarcodeWordmark({
    this.foregroundColor,
    this.onDarkBrand = false,
  });

  final Color? foregroundColor;
  final bool onDarkBrand;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final textColor = foregroundColor ?? colors.primary;
    final barPrimary = onDarkBrand ? Colors.white : colors.primary;
    final barAccent = onDarkBrand
        ? tokens.heroAccentPrimary
        : tokens.wordmarkAccent;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _bar(width: 2.5, height: 15, color: barPrimary),
                  const SizedBox(width: 2),
                  _bar(width: 1.4, height: 15, color: barAccent),
                  const SizedBox(width: 2),
                  _bar(width: 3.2, height: 15, color: barPrimary),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'barcode',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: 'BarcodeWordmark',
                fontWeight: FontWeight.w700,
                fontSize: 21,
                letterSpacing: 1.9,
                height: 1.0,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar({
    required double width,
    required double height,
    required Color color,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(1),
    ),
    child: SizedBox(width: width, height: height),
  );
}

/// Concise, serious header bar displayed directly below the `barcode` AppBar
/// on inner screens so the user always knows the screen's content without fluff.
class AppScreenHeader extends StatelessWidget {
  const AppScreenHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Compact day + numeric date bar placed at the top of both Home screens.
class AppDateStrip extends StatelessWidget {
  const AppDateStrip({super.key, this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final now = (date ?? DateTime.now()).toLocal();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: Row(
          children: [
            Text(
              arabicWeekdayName(now),
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              formatNumericDate(now),
              textDirection: TextDirection.ltr,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: AppTheme.tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String arabicWeekdayName(DateTime date) => switch (date.weekday) {
  DateTime.sunday => 'الأحد',
  DateTime.monday => 'الإثنين',
  DateTime.tuesday => 'الثلاثاء',
  DateTime.wednesday => 'الأربعاء',
  DateTime.thursday => 'الخميس',
  DateTime.friday => 'الجمعة',
  DateTime.saturday => 'السبت',
  _ => '',
};

/// Formats a date using digits only (`YYYY/MM/DD`).
String formatNumericDate(DateTime date) {
  final local = date.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y/$m/$d';
}

/// Standardized elastic liquid pull-to-refresh wrapper styled with the app palette.
class AppLiquidRefresh extends StatelessWidget {
  const AppLiquidRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tokens = AppTheme.tokensOf(context);
    return ElasticLiquidRefresh(
      onRefresh: onRefresh,
      color: tokens.heroStart,
      backgroundColor: colors.surfaceContainerLow,
      height: 104,
      child: child,
    );
  }
}

/// Paints a subtle geometric QR-finder architectural grid in the corner of
/// hero surfaces without competing with foreground typography.
class QrArchitecturalPatternPainter extends CustomPainter {
  const QrArchitecturalPatternPainter({
    required this.color,
    this.isRtl = true,
  });

  final Color color;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final anchorX = isRtl ? 28.0 : size.width - 136.0;
    final anchorY = size.height * 0.16;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(anchorX, anchorY, 88, 88),
        const Radius.circular(18),
      ),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(anchorX + 18, anchorY + 18, 52, 52),
        const Radius.circular(10),
      ),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(anchorX + 34, anchorY + 34, 20, 20),
        const Radius.circular(5),
      ),
      fill,
    );

    const offsets = [
      Offset(102, 10),
      Offset(102, 34),
      Offset(124, 34),
      Offset(10, 104),
      Offset(34, 104),
      Offset(58, 104),
      Offset(102, 74),
      Offset(82, 104),
    ];
    for (final delta in offsets) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(anchorX + delta.dx, anchorY + delta.dy, 12, 12),
          const Radius.circular(3.5),
        ),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant QrArchitecturalPatternPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isRtl != isRtl;
}

/// Tactile rounded icon container used consistently across cards and lists.
class AppIconTile extends StatelessWidget {
  const AppIconTile({
    super.key,
    required this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.size = 44,
    this.radius = 8,
  });

  final Widget icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bg = backgroundColor ?? colors.primaryContainer;
    final fg = foregroundColor ?? colors.onPrimaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: IconTheme.merge(
            data: IconThemeData(color: fg, size: 22),
            child: icon,
          ),
        ),
      ),
    );
  }
}

/// Clean typographic home shortcut card: title on top, live contextual count below,
/// zero icons for an uncluttered editorial layout across all 4 themes.
class EditorialOptionCard extends StatelessWidget {
  const EditorialOptionCard({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.metric,
    this.alertCount = 0,
    this.showBadgeCount = false,
    this.tooltip,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final String? metric;
  final int alertCount;
  final bool showBadgeCount;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = AppTheme.tokensOf(context);

    final Widget? badgeWidget = showBadgeCount
        ? Badge.count(
            count: alertCount,
            isLabelVisible: alertCount > 0,
            backgroundColor: tokens.badgeBackground,
            textColor: Colors.white,
            child: const SizedBox(width: 4, height: 22),
          )
        : null;

    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 92),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    if (badgeWidget != null) ...[
                      const SizedBox(width: 6),
                      badgeWidget,
                    ],
                  ],
                ),
                if (metric != null && metric!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    metric!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? card : Tooltip(message: tooltip, child: card);
  }
}

/// Clean centered state block for empty and error states across screens.
class AppStatePlaceholder extends StatelessWidget {
  const AppStatePlaceholder({
    super.key,
    required this.icon,
    required this.message,
    this.action,
    this.isError = false,
  });

  final IconData icon;
  final String message;
  final Widget? action;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconTile(
                size: 56,
                radius: 10,
                backgroundColor: isError
                    ? colors.errorContainer
                    : colors.primaryContainer,
                foregroundColor: isError
                    ? colors.onErrorContainer
                    : colors.onPrimaryContainer,
                icon: Icon(icon, size: 26),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 12),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared gradient for prominent hero surfaces driven by the active [AppThemePack].
LinearGradient petrolHeroGradient(BuildContext context) {
  final tokens = AppTheme.tokensOf(context);
  return LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [tokens.heroStart, tokens.heroEnd],
  );
}

/// Paints the active theme pack's infinite-resolution symmetrical vector artwork inside hero cards.
Widget themeHeroPattern(BuildContext context, {required bool isRtl}) {
  final tokens = AppTheme.tokensOf(context);
  return RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          isComplex: true,
          willChange: false,
          painter: HeroThemeArtPainter(
            pack: tokens.pack,
            accentPrimary: tokens.heroAccentPrimary,
            accentSecondary: tokens.heroAccentSecondary,
            isRtl: isRtl,
          ),
        ),
        // Subtle readability scrim on the text side (right in RTL) preserving crisp artwork on the left
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                tokens.heroEnd.withValues(alpha: 0.28),
                tokens.heroEnd.withValues(alpha: 0.08),
                Colors.transparent,
              ],
              stops: const [0.0, 0.50, 1.0],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Visual theme pack picker modal: lightweight miniature UI previews
/// (without quirky theme names) + color palette circles on the end side.
Future<void> showThemePackPicker(
  BuildContext context,
  ThemeController theme,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => ListenableBuilder(
      listenable: theme,
      builder: (context, _) {
        final t = Theme.of(context);
        final colors = t.colorScheme;
        final isDark = t.brightness == Brightness.dark;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.84,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('ألوان التطبيق والباركود', style: t.textTheme.titleLarge),
                  const SizedBox(height: 14),
                  for (final pack in AppThemePack.values) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        margin: EdgeInsets.zero,
                        color: theme.pack == pack
                            ? colors.primaryContainer.withValues(alpha: 0.55)
                            : colors.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: theme.pack == pack
                                ? colors.primary
                                : colors.outlineVariant,
                            width: theme.pack == pack ? 1.8 : 1,
                          ),
                        ),
                        child: InkWell(
                          key: ValueKey('theme-pack-${pack.id}'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            theme.setPack(pack);
                            Navigator.of(sheetContext).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                // Lightweight miniature UI preview (canvas + hero + 2 cards + QR art)
                                _ThemeMiniPreview(pack: pack, isDark: isDark),
                                const SizedBox(width: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        isComplex: true,
                                        willChange: false,
                                        painter: QrCardArtPainter(
                                          pack: pack,
                                          variant: 0,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                // Color palette dots on the left (end in RTL)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final c in pack.previewColors.take(3))
                                      Container(
                                        width: 14,
                                        height: 14,
                                        margin: const EdgeInsetsDirectional.only(
                                          start: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.black.withValues(
                                              alpha: 0.14,
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      theme.pack == pack
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      size: 20,
                                      color: theme.pack == pack
                                          ? colors.primary
                                          : colors.outline,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ThemeMiniPreview extends StatelessWidget {
  const _ThemeMiniPreview({required this.pack, required this.isDark});

  final AppThemePack pack;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final previewTheme = AppTheme.build(
      pack,
      isDark ? Brightness.dark : Brightness.light,
    );
    final c = previewTheme.colorScheme;
    final tokens = previewTheme.extension<AppThemeTokens>()!;
    return Container(
      width: 82,
      height: 52,
      decoration: BoxDecoration(
        color: previewTheme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.subtleBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 10,
            color: c.surfaceContainerLowest,
            alignment: Alignment.center,
            child: Container(
              width: 24,
              height: 3,
              decoration: BoxDecoration(
                color: c.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                children: [
                  Container(
                    height: 14,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [tokens.heroStart, tokens.heroEnd],
                      ),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: tokens.subtleBorder,
                                width: 0.6,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: tokens.subtleBorder,
                                width: 0.6,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
