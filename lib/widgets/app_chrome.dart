import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'elastic_liquid_refresh.dart';

/// Standardized AppBar keeping the wordmark fixed as `barcode` on every screen.
AppBar barcodeAppBar({
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  bool automaticallyImplyLeading = true,
  Color? backgroundColor,
  Color? foregroundColor,
}) => AppBar(
  centerTitle: true,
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
    final textColor = foregroundColor ?? colors.primary;
    final barPrimary = onDarkBrand ? Colors.white : colors.primary;
    final barAccent = onDarkBrand ? const Color(0xFFF3B3AC) : AppTheme.coral;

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
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Text(
              arabicWeekdayName(now),
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurface,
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
    return ElasticLiquidRefresh(
      onRefresh: onRefresh,
      color: AppTheme.petrol,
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
    this.radius = 12,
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
                radius: 16,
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

/// Shared gradient for prominent primary petrol brand headers.
LinearGradient petrolHeroGradient(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: dark
        ? const [Color(0xFF154B5D), Color(0xFF0D2D38)]
        : const [AppTheme.petrol, AppTheme.petrolDeep],
  );
}
