import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_theme_pack.dart';

/// Sequential non-repeating cycle (0 -> 1 -> 2 -> 3 -> 0...) cached per
/// (sessionId, token) so active QR cards never flicker on rebuilds and no
/// background repeats until all 4 variants have been shown across all themes.
final Map<String, int> _assignedQrVariants = <String, int>{};
int _nextQrVariantCursor = 0;

int pickQrArtVariant(int sessionId, String token) {
  final key = '$sessionId:$token';
  final existing = _assignedQrVariants[key];
  if (existing != null) return existing;
  final assigned = _nextQrVariantCursor;
  _nextQrVariantCursor = (_nextQrVariantCursor + 1) & 3;
  if (_assignedQrVariants.length >= 128) {
    _assignedQrVariants.remove(_assignedQrVariants.keys.first);
  }
  _assignedQrVariants[key] = assigned;
  return assigned;
}

@visibleForTesting
void resetQrArtSequence() {
  _assignedQrVariants.clear();
  _nextQrVariantCursor = 0;
}

/// Inner rounded-square decorative QR art card that nests inside the lecture's
/// outer info card, preserving a pure white scannable quiet zone in the center.
class QrArtCard extends StatelessWidget {
  const QrArtCard({
    super.key,
    required this.pack,
    required this.variant,
    required this.qrChild,
    this.cardSize = 312,
    this.quietBoxSize,
    this.quietPadding = 14,
    this.borderRadius = 10,
  });

  final AppThemePack pack;
  final int variant;
  final Widget qrChild;
  final double cardSize;
  final double? quietBoxSize;
  final double quietPadding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final border = AppTheme.subtleBorder(context);
    final boxSize = (quietBoxSize ?? (cardSize * 0.68)).clamp(0.0, cardSize);

    return Container(
      width: cardSize,
      height: cardSize,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: quietPadding > 0
            ? Border.all(color: border.withValues(alpha: 0.65))
            : null,
        boxShadow: [
          if (quietPadding > 0)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                willChange: false,
                painter: QrCardArtPainter(pack: pack, variant: variant % 4),
              ),
            ),
          ),
          // Natural pure-white high-contrast Quiet Zone framing the QR
          Container(
            width: boxSize,
            height: boxSize,
            padding: EdgeInsets.all(quietPadding),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(quietPadding > 0 ? 12 : 4),
              boxShadow: [
                if (quietPadding > 0)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.09),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
              ],
            ),
            child: Center(child: qrChild),
          ),
        ],
      ),
    );
  }
}

/// Infinite-resolution pure-vector Canvas painter rendering all 16 approved
/// QR card backgrounds (1B Studio, 2A Neutral 60-30-10, 3A Terracotta, 4B Coral)
/// in a normalized 400x400 coordinate space matching Web SVGs 1:1.
class QrCardArtPainter extends CustomPainter {
  const QrCardArtPainter({required this.pack, required this.variant});

  final AppThemePack pack;
  final int variant;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 400.0, size.height / 400.0);
    final v = ((variant % 4) + 4) % 4;
    switch (pack) {
      case AppThemePack.studio:
        _paintStudio1B(canvas, v);
      case AppThemePack.coastal:
        _paintCoastal2A(canvas, v);
      case AppThemePack.terracotta:
        _paintTerracotta3A(canvas, v);
      case AppThemePack.coral:
        _paintCoral4B(canvas, v);
    }
    canvas.restore();
  }

  // ── Theme 1 (1B): Petrol-Teal + Bright Aqua + Refined Warm Amber-Gold ──
  void _paintStudio1B(Canvas canvas, int v) {
    if (v == 0) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFF9FCFB));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(310, 0)
          ..cubicTo(225, 96, 138, 118, 0, 156)
          ..close(),
        const Color(0xFF084247),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(210, 0)
          ..cubicTo(152, 64, 92, 84, 0, 106)
          ..close(),
        const Color(0xFF19A7A8),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 400)
          ..lineTo(0, 306)
          ..cubicTo(135, 256, 265, 344, 400, 282)
          ..lineTo(400, 400)
          ..close(),
        const Color(0xFF0B666B),
      );
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(18, 124)
          ..cubicTo(128, 84, 218, 68, 286, 12),
        const Color(0xFFF0B94E),
        3.2,
        9,
        7,
      );
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(16, 334)
          ..cubicTo(146, 286, 266, 364, 388, 312),
        const Color(0xFFF0B94E),
        3.2,
        9,
        7,
      );
      canvas.drawCircle(
        const Offset(344, 56),
        28,
        Paint()..color = const Color(0xFFF0B94E),
      );
      canvas.drawCircle(
        const Offset(344, 56),
        40,
        Paint()
          ..color = const Color(0xFFE8A438).withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        const Offset(48, 226),
        14,
        Paint()..color = const Color(0xFF2EDBD0),
      );
      _drawStar4(canvas, 356, 224, 11, const Color(0xFF0B666B).withValues(alpha: 0.7));
    } else if (v == 1) {
      _fillRect(canvas, 0, 0, 400, 400, Colors.white);
      _fillRect(canvas, 0, 0, 248, 236, const Color(0xFF0B666B));
      canvas.drawRect(
        const Rect.fromLTWH(16, 16, 216, 204),
        Paint()
          ..color = const Color(0xFFF0B94E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      _fillRect(
        canvas,
        214,
        214,
        186,
        186,
        const Color(0xFF32DDD2).withValues(alpha: 0.34),
      );
      _fillPolygon(
        canvas,
        const [Offset(0, 285), Offset(115, 400), Offset(0, 400)],
        const Color(0xFFF0B94E),
      );
      _fillPolygon(
        canvas,
        const [Offset(285, 0), Offset(400, 0), Offset(400, 115)],
        const Color(0xFF083C41),
      );
      _drawDots(canvas, 28, 30, 4, 3, 13, const Color(0xFFF0B94E).withValues(alpha: 0.9), 2.5);
      _drawDots(canvas, 344, 240, 2, 6, 15, const Color(0xFF0B666B).withValues(alpha: 0.85), 3.0);
      canvas.drawLine(
        const Offset(256, 362),
        const Offset(366, 362),
        Paint()
          ..color = const Color(0xFFE8A438)
          ..strokeWidth = 5,
      );
    } else if (v == 2) {
      _fillRect(canvas, 0, 0, 400, 400, Colors.white);
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(180, 0)
          ..cubicTo(110, 72, 64, 114, 0, 176)
          ..close(),
        const Color(0xFF2EDBD0).withValues(alpha: 0.55),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(400, 400)
          ..lineTo(220, 400)
          ..cubicTo(290, 328, 336, 286, 400, 224)
          ..close(),
        const Color(0xFF2EDBD0).withValues(alpha: 0.55),
      );
      canvas.drawCircle(
        const Offset(200, 200),
        168,
        Paint()..color = const Color(0xFF084247),
      );
      _drawDashedPath(
        canvas,
        Path()..addOval(Rect.fromCircle(center: const Offset(200, 200), radius: 176)),
        const Color(0xFFE8A438),
        2.4,
        10,
        7,
      );
      _drawRings(canvas, 344, 58, const [12, 24, 36], const Color(0xFFE8A438).withValues(alpha: 0.9), 2.4);
      _drawRings(canvas, 56, 342, const [12, 24, 36], const Color(0xFF0B6B70).withValues(alpha: 0.75), 2.4);
      _drawStar4(canvas, 340, 340, 12, const Color(0xFF084247).withValues(alpha: 0.85));
      _drawStar4(canvas, 58, 58, 10, Colors.white.withValues(alpha: 0.9));
    } else {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFF5FBF9));
      final ribbonPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFF084247), Color(0xFF11868A), Color(0xFF3AE2D6)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(const Rect.fromLTWH(0, 0, 400, 400));
      canvas.drawPath(
        Path()
          ..moveTo(-20, 345)
          ..cubicTo(90, 215, 225, 255, 420, 55)
          ..lineTo(420, 148)
          ..cubicTo(255, 315, 115, 275, -20, 415)
          ..close(),
        ribbonPaint,
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(-15, 292)
          ..cubicTo(95, 168, 225, 208, 415, 12)
          ..lineTo(415, 40)
          ..cubicTo(235, 224, 105, 186, -15, 320)
          ..close(),
        const Color(0xFFF0B94E),
      );
      final linePaint = Paint()
        ..color = const Color(0xFF0B6B70).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      canvas.drawPath(
        Path()
          ..moveTo(-10, 112)
          ..cubicTo(95, 44, 165, 124, 248, 20),
        linePaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(168, 386)
          ..cubicTo(252, 292, 315, 362, 405, 284),
        linePaint,
      );
      _drawDots(canvas, 30, 32, 4, 3, 13, const Color(0xFF0B6B70).withValues(alpha: 0.45), 2.5);
      _drawDots(canvas, 312, 336, 4, 3, 13, const Color(0xFFE8A438).withValues(alpha: 0.75), 2.5);
    }
  }

  // ── Theme 2 (2A): Neutral 60-30-10 Midnight Navy + Warm Alabaster + Gold & Blush ──
  void _paintCoastal2A(Canvas canvas, int v) {
    if (v == 0) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFBF0F1));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(318, 0)
          ..cubicTo(235, 88, 145, 104, 0, 156)
          ..close(),
        const Color(0xFF0E3847),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 400)
          ..lineTo(0, 322)
          ..cubicTo(136, 276, 266, 348, 400, 296)
          ..lineTo(400, 400)
          ..close(),
        const Color(0xFF0E3847),
      );
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(12, 122)
          ..cubicTo(122, 86, 212, 66, 290, 10),
        const Color(0xFFF5C84B),
        3.0,
        9,
        7,
      );
      _drawDashedPath(
        canvas,
        Path()
          ..moveTo(14, 348)
          ..cubicTo(142, 304, 268, 370, 386, 322),
        const Color(0xFFF5C84B),
        3.0,
        9,
        7,
      );
      canvas.drawCircle(const Offset(388, 182), 62, Paint()..color = const Color(0xFF0E3847));
      canvas.drawCircle(const Offset(388, 182), 28, Paint()..color = const Color(0xFFF5C84B));
      canvas.drawCircle(const Offset(46, 212), 18, Paint()..color = const Color(0xFF0E3847));
      canvas.drawCircle(const Offset(96, 392), 28, Paint()..color = const Color(0xFFF5C84B));
      canvas.drawCircle(const Offset(308, 392), 28, Paint()..color = const Color(0xFFF5C84B));
      canvas.drawCircle(const Offset(332, 58), 7, Paint()..color = const Color(0xFF0E3847));
      canvas.drawCircle(const Offset(362, 88), 5, Paint()..color = const Color(0xFFF5C84B));
      canvas.drawCircle(const Offset(52, 264), 6, Paint()..color = const Color(0xFFF5C84B));
    } else if (v == 1) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFF8F6F1));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(192, 0)
          ..cubicTo(118, 74, 78, 122, 0, 184)
          ..close(),
        const Color(0xFF1C5366).withValues(alpha: 0.22),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(132, 0)
          ..cubicTo(82, 52, 46, 84, 0, 128)
          ..close(),
        const Color(0xFFF7CAD3).withValues(alpha: 0.72),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 308)
          ..cubicTo(108, 326, 178, 360, 232, 400)
          ..lineTo(0, 400)
          ..close(),
        const Color(0xFF1C5366).withValues(alpha: 0.22),
      );
      canvas.drawCircle(const Offset(200, 200), 166, Paint()..color = const Color(0xFF0E3847));
      final ripple = Paint()
        ..color = const Color(0xFFD9A526)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      for (final d in const [0.0, 18.0, 36.0, 54.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(270 + d, 395 + d * 0.28)
            ..cubicTo(295 + d * 0.9, 342 + d * 0.74, 342 + d * 0.67, 320 + d * 0.85, 395 + d * 0.28, 270 + d),
          ripple,
        );
      }
      _drawStar4(canvas, 348, 52, 13, const Color(0xFF0E3847).withValues(alpha: 0.85));
      _drawStar4(canvas, 318, 86, 8, const Color(0xFFD9A526).withValues(alpha: 0.9));
      _drawStar4(canvas, 52, 336, 11, const Color(0xFF0E3847).withValues(alpha: 0.8));
    } else if (v == 2) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFF9E5E8));
      final riverPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF174E61), Color(0xFF0C2F3C)],
        ).createShader(const Rect.fromLTWH(0, 0, 400, 400));
      canvas.drawPath(
        Path()
          ..moveTo(0, 46)
          ..cubicTo(125, -8, 255, 128, 400, 58)
          ..lineTo(400, 342)
          ..cubicTo(268, 398, 132, 272, 0, 348)
          ..close(),
        riverPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, 78)
          ..cubicTo(122, 24, 252, 154, 400, 88),
        Paint()
          ..color = const Color(0xFFF5C84B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, 318)
          ..cubicTo(132, 246, 266, 368, 400, 312),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      canvas.drawCircle(const Offset(48, 44), 38, Paint()..color = const Color(0xFFF5C84B));
      canvas.drawCircle(const Offset(354, 356), 40, Paint()..color = const Color(0xFFF5C84B));
      _drawStar4(canvas, 344, 42, 11, const Color(0xFF0E3847).withValues(alpha: 0.75));
      _drawStar4(canvas, 44, 344, 11, const Color(0xFF0E3847).withValues(alpha: 0.75));
      _drawStar4(canvas, 52, 232, 9, const Color(0xFFF7CAD3).withValues(alpha: 0.9));
    } else {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFAF8F3));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(248, 0)
          ..cubicTo(295, 82, 342, 114, 400, 132)
          ..lineTo(400, 326)
          ..cubicTo(220, 318, 92, 246, 0, 182)
          ..close(),
        const Color(0xFFF6CE58).withValues(alpha: 0.88),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 328)
          ..cubicTo(128, 348, 224, 282, 400, 318)
          ..lineTo(400, 400)
          ..lineTo(0, 400)
          ..close(),
        const Color(0xFF0E3847),
      );
      canvas.drawPath(
        Path()
          ..moveTo(0, 304)
          ..cubicTo(128, 326, 232, 262, 400, 296),
        Paint()
          ..color = const Color(0xFF0E3847)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      final stripe = Paint()
        ..color = const Color(0xFF0E3847).withValues(alpha: 0.7)
        ..strokeWidth = 3;
      canvas.drawLine(const Offset(20, 22), const Offset(108, 22), stripe);
      canvas.drawLine(const Offset(20, 32), const Offset(92, 32), stripe);
      canvas.drawLine(const Offset(20, 42), const Offset(76, 42), stripe);
      canvas.save();
      canvas.translate(202, 42);
      canvas.rotate(math.pi / 4);
      _drawDots(canvas, 0, 0, 4, 4, 10, const Color(0xFF0E3847).withValues(alpha: 0.85), 2.3);
      canvas.restore();
      canvas.drawCircle(const Offset(44, 112), 24, Paint()..color = const Color(0xFFF7CAD3));
      canvas.drawCircle(const Offset(356, 48), 26, Paint()..color = const Color(0xFF0E3847));
    }
  }

  // ── Theme 3 (3A): Terracotta Architectural Symmetry Quartet ──
  void _paintTerracotta3A(Canvas canvas, int v) {
    const espresso = Color(0xFF4E3222);
    const terra = Color(0xFFCC7342);
    const peach = Color(0xFFF4CEB0);
    const ivory = Color(0xFFFAF5EE);

    if (v == 0) {
      _fillRect(canvas, 0, 0, 400, 400, terra);
      _fillPolygon(canvas, const [Offset(140, 0), Offset(400, 0), Offset(400, 260)], espresso);
      _fillPolygon(canvas, const [Offset(0, 168), Offset(232, 400), Offset(0, 400)], peach);
      _drawDiagDots(canvas, 282, 22, 5, 5, 14, const Color(0xFFF8E3D0).withValues(alpha: 0.72), 2.6);
      _drawDiagDots(canvas, 22, 294, 5, 4, 14, Colors.white.withValues(alpha: 0.85), 2.5);
    } else if (v == 1) {
      _fillRect(canvas, 0, 0, 400, 400, peach);
      _fillPolygon(canvas, const [Offset(0, 78), Offset(78, 0), Offset(400, 322), Offset(322, 400)], terra);
      _fillPolygon(canvas, const [Offset(274, 0), Offset(342, 0), Offset(0, 342), Offset(0, 274)], espresso);
      _fillPolygon(canvas, const [Offset(400, 118), Offset(400, 186), Offset(186, 400), Offset(118, 400)], espresso);
      final whiteLine = Paint()
        ..color = ivory
        ..strokeWidth = 5;
      canvas.drawLine(const Offset(0, 98), const Offset(98, 0), whiteLine);
      canvas.drawLine(const Offset(302, 400), const Offset(400, 302), whiteLine);
      final terraLine = Paint()
        ..color = terra
        ..strokeWidth = 3.5;
      canvas.drawLine(const Offset(256, 0), const Offset(0, 256), terraLine);
      canvas.drawLine(const Offset(400, 100), const Offset(100, 400), terraLine);
    } else if (v == 2) {
      _fillRect(canvas, 0, 0, 400, 400, ivory);
      _fillRect(canvas, 200, 0, 200, 200, terra);
      _fillPolygon(canvas, const [Offset(200, 0), Offset(400, 0), Offset(300, 100)], espresso);
      _fillPolygon(canvas, const [Offset(200, 100), Offset(300, 200), Offset(200, 200)], espresso);
      _fillPolygon(
        canvas,
        const [Offset(300, 100), Offset(400, 200), Offset(300, 200), Offset(250, 150)],
        const Color(0xFFE39A6C),
      );
      _fillRect(canvas, 0, 200, 200, 200, terra);
      _fillPolygon(canvas, const [Offset(0, 200), Offset(100, 300), Offset(0, 400)], espresso);
      _fillPolygon(canvas, const [Offset(100, 200), Offset(200, 200), Offset(200, 300)], espresso);
      _fillPolygon(
        canvas,
        const [Offset(100, 300), Offset(200, 300), Offset(150, 350)],
        const Color(0xFF9E5630),
      );
      _drawDashedPath(
        canvas,
        Path()..addArc(Rect.fromCircle(center: const Offset(200, 200), radius: 164), math.pi, math.pi / 2),
        terra,
        3.0,
        9,
        7,
      );
      _drawDashedPath(
        canvas,
        Path()..addArc(Rect.fromCircle(center: const Offset(200, 200), radius: 164), 0, math.pi / 2),
        terra,
        3.0,
        9,
        7,
      );
      final cornerPaint = Paint()
        ..color = terra
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6;
      canvas.drawPath(Path()..moveTo(20, 126)..lineTo(20, 20)..lineTo(126, 20), cornerPaint);
      canvas.drawPath(Path()..moveTo(274, 380)..lineTo(380, 380)..lineTo(380, 274), cornerPaint);
    } else {
      _fillRect(canvas, 0, 0, 400, 400, ivory);
      _fillPolygon(
        canvas,
        const [Offset(0, 336), Offset(336, 0), Offset(400, 0), Offset(400, 64), Offset(64, 400), Offset(0, 400)],
        espresso,
      );
      _fillPolygon(
        canvas,
        const [Offset(0, 276), Offset(276, 0), Offset(336, 0), Offset(0, 336)],
        terra,
      );
      _fillPolygon(
        canvas,
        const [Offset(64, 400), Offset(400, 64), Offset(400, 128), Offset(128, 400)],
        const Color(0xFFF2C9A8),
      );
      canvas.drawRect(
        const Rect.fromLTWH(26, 26, 348, 348),
        Paint()
          ..color = espresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.drawLine(const Offset(0, 242), const Offset(242, 0), Paint()..color = terra..strokeWidth = 2.5);
      canvas.drawLine(const Offset(158, 400), const Offset(400, 158), Paint()..color = espresso..strokeWidth = 2.5);
    }
  }

  // ── Theme 4 (4B): Feminine Coral-Rose + Sunny Warm Yellow + Subtle Espresso ──
  void _paintCoral4B(Canvas canvas, int v) {
    const espresso = Color(0xFF4A2B18);
    if (v == 0) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFDF5F2));
      _fillPath(
        canvas,
        Path()
          ..moveTo(56, 364)
          ..lineTo(56, 172)
          ..arcToPoint(const Offset(200, 28), radius: const Radius.circular(144))
          ..lineTo(200, 364)
          ..close(),
        const Color(0xFFE6737C),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(200, 28)
          ..arcToPoint(const Offset(344, 172), radius: const Radius.circular(144))
          ..lineTo(344, 364)
          ..lineTo(200, 364)
          ..close(),
        const Color(0xFFF8CA52),
      );
      _fillRect(canvas, 0, 0, 200, 400, const Color(0xFFFBD8DA).withValues(alpha: 0.28));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 246)
          ..arcToPoint(const Offset(102, 348), radius: const Radius.circular(102))
          ..lineTo(102, 400)
          ..lineTo(0, 400)
          ..close(),
        const Color(0xFFF8CA52),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(400, 0)
          ..lineTo(400, 132)
          ..arcToPoint(const Offset(268, 0), radius: const Radius.circular(132))
          ..close(),
        const Color(0xFFE6737C).withValues(alpha: 0.72),
      );
      canvas.drawPath(
        Path()
          ..moveTo(42, 374)
          ..lineTo(42, 172)
          ..arcToPoint(const Offset(358, 172), radius: const Radius.circular(158))
          ..lineTo(358, 374)
          ..close(),
        Paint()
          ..color = espresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    } else if (v == 1) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFDF5F2));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(248, 0)
          ..cubicTo(186, 78, 108, 62, 0, 136)
          ..close(),
        const Color(0xFFE2626D),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(196, 0)
          ..cubicTo(142, 54, 82, 44, 0, 96)
          ..close(),
        const Color(0xFFF29EA5).withValues(alpha: 0.65),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(400, 400)
          ..lineTo(152, 400)
          ..cubicTo(216, 324, 294, 338, 400, 264)
          ..close(),
        const Color(0xFFE2626D),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(400, 400)
          ..lineTo(214, 400)
          ..cubicTo(266, 346, 326, 356, 400, 302)
          ..close(),
        const Color(0xFFF4A7AE).withValues(alpha: 0.65),
      );
      canvas.drawCircle(const Offset(312, 78), 34, Paint()..color = const Color(0xFFF7C94D));
      canvas.drawCircle(
        const Offset(312, 78),
        46,
        Paint()
          ..color = const Color(0xFFF7C94D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      _drawRings(canvas, 0, 148, const [26, 40, 54, 68], espresso.withValues(alpha: 0.55), 1.8);
      _drawRings(canvas, 400, 252, const [26, 40, 54, 68], espresso.withValues(alpha: 0.55), 1.8);
      canvas.drawCircle(const Offset(48, 332), 24, Paint()..color = const Color(0xFFF7C94D).withValues(alpha: 0.82));
      canvas.drawCircle(const Offset(88, 364), 8, Paint()..color = const Color(0xFFE2626D));
      canvas.drawCircle(const Offset(236, 46), 6, Paint()..color = espresso.withValues(alpha: 0.65));
    } else if (v == 2) {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFCF4F0));
      final coralRibbon = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFFD95360), Color(0xFFEF848C)],
        ).createShader(const Rect.fromLTWH(0, 0, 400, 400));
      canvas.drawPath(
        Path()
          ..moveTo(-20, 356)
          ..cubicTo(86, 244, 212, 290, 420, 76)
          ..lineTo(420, 156)
          ..cubicTo(228, 352, 98, 308, -20, 426)
          ..close(),
        coralRibbon,
      );
      final goldRibbon = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFAD360), Color(0xFFE5AE2A)],
        ).createShader(const Rect.fromLTWH(180, 0, 232, 180));
      canvas.drawPath(
        Path()
          ..moveTo(188, 0)
          ..lineTo(288, 0)
          ..cubicTo(252, 68, 304, 114, 412, 102)
          ..lineTo(412, 166)
          ..cubicTo(268, 182, 206, 106, 224, 0)
          ..close(),
        goldRibbon,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-12, 248)
          ..cubicTo(92, 162, 162, 212, 274, 78),
        Paint()
          ..color = espresso.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      canvas.drawPath(
        Path()
          ..moveTo(98, 392)
          ..cubicTo(192, 294, 286, 356, 408, 242),
        Paint()
          ..color = espresso.withValues(alpha: 0.68)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-10, 124)
          ..cubicTo(74, 42, 138, 112, 198, 18),
        Paint()
          ..color = const Color(0xFFE5AE2A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.drawCircle(const Offset(62, 72), 14, Paint()..color = const Color(0xFFF7C94D).withValues(alpha: 0.7));
      canvas.drawCircle(const Offset(348, 342), 16, Paint()..color = const Color(0xFFE6737C).withValues(alpha: 0.65));
    } else {
      _fillRect(canvas, 0, 0, 400, 400, const Color(0xFFFDF6F3));
      _fillPath(
        canvas,
        Path()
          ..moveTo(0, 0)
          ..lineTo(190, 0)
          ..cubicTo(156, 82, 84, 128, 0, 154)
          ..close(),
        const Color(0xFFE46B75),
      );
      _fillPath(
        canvas,
        Path()
          ..moveTo(400, 400)
          ..lineTo(210, 400)
          ..cubicTo(244, 318, 316, 272, 400, 246)
          ..close(),
        const Color(0xFFE46B75),
      );
      canvas.drawCircle(const Offset(348, 64), 56, Paint()..color = const Color(0xFFF8CA52));
      canvas.drawCircle(const Offset(52, 336), 54, Paint()..color = const Color(0xFFF8CA52));
      final arcLine = Paint()
        ..color = espresso
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      canvas.drawPath(Path()..moveTo(236, 0)..cubicTo(256, 96, 312, 146, 400, 162), arcLine);
      canvas.drawPath(Path()..moveTo(0, 238)..cubicTo(88, 254, 144, 304, 164, 400), arcLine);
      _drawDots(canvas, 26, 178, 3, 4, 11, const Color(0xFFE46B75).withValues(alpha: 0.65), 2.2);
      _drawDots(canvas, 344, 186, 3, 4, 11, const Color(0xFFE46B75).withValues(alpha: 0.65), 2.2);
      canvas.drawCircle(const Offset(152, 36), 18, Paint()..color = const Color(0xFFF8CA52).withValues(alpha: 0.8));
      canvas.drawCircle(const Offset(248, 364), 18, Paint()..color = const Color(0xFFF8CA52).withValues(alpha: 0.8));
    }
  }

  @override
  bool shouldRepaint(covariant QrCardArtPainter oldDelegate) =>
      oldDelegate.pack != pack || oldDelegate.variant != variant;
}

/// Infinite-resolution pure-vector Hero banner painter preserving disciplined
/// architectural symmetry & clean geometry on the leading artwork side while
/// keeping the RTL Arabic text side calm and high-contrast.
class HeroThemeArtPainter extends CustomPainter {
  const HeroThemeArtPainter({
    required this.pack,
    required this.accentPrimary,
    required this.accentSecondary,
    this.isRtl = true,
  });

  final AppThemePack pack;
  final Color accentPrimary;
  final Color accentSecondary;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (!isRtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // Scale normalized 800x360 artwork cleanly to fill without distortion
    final scale = math.max(size.width / 800.0, size.height / 360.0);
    final dy = (size.height - 360.0 * scale) / 2.0;
    canvas.translate(0, dy);
    canvas.scale(scale, scale);

    switch (pack) {
      case AppThemePack.studio:
        _paintHeroStudio1B(canvas);
      case AppThemePack.coastal:
        _paintHeroCoastal2A(canvas);
      case AppThemePack.terracotta:
        _paintHeroTerracotta3A(canvas);
      case AppThemePack.coral:
        _paintHeroCoral4B(canvas);
    }

    canvas.restore();
  }

  // 1B Hero: Symmetrical Petrol-Teal & Aqua geometric diagonals + precision Amber accent
  void _paintHeroStudio1B(Canvas canvas) {
    _fillRect(
      canvas,
      0,
      0,
      800,
      360,
      const Color(0xFF08393E),
      shader: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0D666B), Color(0xFF08393E)],
      ).createShader(const Rect.fromLTWH(0, 0, 800, 360)),
    );
    // Clean symmetrical mirrored chevron planes anchored on the left
    _fillPolygon(
      canvas,
      const [Offset(0, 0), Offset(220, 0), Offset(100, 180), Offset(220, 360), Offset(0, 360)],
      const Color(0xFF0F767C).withValues(alpha: 0.62),
    );
    _fillPolygon(
      canvas,
      const [Offset(0, 0), Offset(136, 0), Offset(40, 180), Offset(136, 360), Offset(0, 360)],
      const Color(0xFF19A5A7).withValues(alpha: 0.55),
    );
    // Crisp parallel cyan accent ribbon
    _fillPolygon(
      canvas,
      const [Offset(172, 0), Offset(198, 0), Offset(78, 180), Offset(198, 360), Offset(172, 360), Offset(52, 180)],
      const Color(0xFF2EDBD0).withValues(alpha: 0.78),
    );
    // Symmetrical fine Warm-Amber dashed chevron line
    _drawDashedPath(
      canvas,
      Path()
        ..moveTo(234, 0)
        ..lineTo(114, 180)
        ..lineTo(234, 360),
      const Color(0xFFF0B94E),
      3.0,
      10,
      7,
    );
    // Symmetrical golden focus node at the geometric center vertex
    canvas.drawCircle(const Offset(114, 180), 16, Paint()..color = const Color(0xFFF0B94E));
    canvas.drawCircle(
      const Offset(114, 180),
      28,
      Paint()
        ..color = const Color(0xFFF0B94E).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _drawDots(canvas, 244, 148, 4, 4, 14, const Color(0xFF8BF2EA).withValues(alpha: 0.45), 2.2);
  }

  // 2A Hero: Symmetrical Midnight Navy concentric geometric arches + Sunny Gold dashed stitch + Blush trim
  void _paintHeroCoastal2A(Canvas canvas) {
    _fillRect(
      canvas,
      0,
      0,
      800,
      360,
      const Color(0xFF0B2A36),
      shader: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF134457), Color(0xFF0B2A36)],
      ).createShader(const Rect.fromLTWH(0, 0, 800, 360)),
    );
    // Symmetrical centered semicircular arches anchored cleanly at the left midpoint (0, 180)
    canvas.drawCircle(
      const Offset(0, 180),
      252,
      Paint()..color = const Color(0xFF185066).withValues(alpha: 0.62),
    );
    canvas.drawCircle(
      const Offset(0, 180),
      188,
      Paint()..color = const Color(0xFF1F6078).withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      const Offset(0, 180),
      118,
      Paint()..color = const Color(0xFF0E3847),
    );
    // Precision dashed Sunny Gold geometric orbit
    _drawDashedPath(
      canvas,
      Path()..addOval(Rect.fromCircle(center: const Offset(0, 180), radius: 214)),
      const Color(0xFFF5C84B),
      3.0,
      10,
      7,
    );
    // Delicate Soft Blush inner concentric arc
    canvas.drawCircle(
      const Offset(0, 180),
      152,
      Paint()
        ..color = const Color(0xFFF7CAD3).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    // Symmetrical golden sun & star accents along the vertical axis
    canvas.drawCircle(const Offset(58, 180), 18, Paint()..color = const Color(0xFFF5C84B));
    _drawStar4(canvas, 152, 74, 9, const Color(0xFFF7CAD3).withValues(alpha: 0.9));
    _drawStar4(canvas, 152, 286, 9, const Color(0xFFF7CAD3).withValues(alpha: 0.9));
    _drawDots(canvas, 256, 152, 4, 3, 14, const Color(0xFFF5C84B).withValues(alpha: 0.42), 2.1);
  }

  // 3A Hero: Razor-sharp Swiss architectural symmetry in Espresso, Terracotta & Warm Peach
  void _paintHeroTerracotta3A(Canvas canvas) {
    _fillRect(
      canvas,
      0,
      0,
      800,
      360,
      const Color(0xFF422A1B),
      shader: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF5C3C28), Color(0xFF422A1B)],
      ).createShader(const Rect.fromLTWH(0, 0, 800, 360)),
    );
    // Crisp symmetrical 45-degree mitered chevron bands mirroring across y = 180
    _fillPolygon(
      canvas,
      const [Offset(0, 0), Offset(92, 0), Offset(272, 180), Offset(92, 360), Offset(0, 360), Offset(180, 180)],
      const Color(0xFFCC7342),
    );
    _fillPolygon(
      canvas,
      const [Offset(118, 0), Offset(156, 0), Offset(336, 180), Offset(156, 360), Offset(118, 360), Offset(298, 180)],
      const Color(0xFFF4CEB0).withValues(alpha: 0.88),
    );
    // Clean inner dark-espresso symmetrical triangle on the left edge with orderly dot constellation
    _fillPolygon(
      canvas,
      const [Offset(0, 26), Offset(154, 180), Offset(0, 334)],
      const Color(0xFF3A2416),
    );
    // Crisp architectural hairline outline mirroring the chevron
    final hairline = Paint()
      ..color = const Color(0xFFFAF5EE).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawPath(
      Path()
        ..moveTo(104, 0)
        ..lineTo(284, 180)
        ..lineTo(104, 360),
      hairline,
    );
    // Orderly symmetrical dot triangle inside the espresso wedge
    final dotPaint = Paint()..color = const Color(0xFFF4CEB0).withValues(alpha: 0.85);
    for (var row = 0; row < 5; row++) {
      final count = 5 - row;
      final startY = 180.0 - (count - 1) * 14.0;
      for (var i = 0; i < count; i++) {
        canvas.drawCircle(Offset(26.0 + row * 18.0, startY + i * 28.0), 2.5, dotPaint);
      }
    }
  }

  // 4B Hero: Disciplined feminine architectural arches in Coral-Rose, Sunny Yellow & fine Espresso hairlines
  void _paintHeroCoral4B(Canvas canvas) {
    _fillRect(
      canvas,
      0,
      0,
      800,
      360,
      const Color(0xFFA83544),
      shader: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFDF606B), Color(0xFFB13847)],
      ).createShader(const Rect.fromLTWH(0, 0, 800, 360)),
    );
    // Symmetrical layered sunrise arches centered cleanly on the left edge (0, 180)
    canvas.drawCircle(
      const Offset(0, 180),
      244,
      Paint()..color = const Color(0xFFE97982).withValues(alpha: 0.52),
    );
    canvas.drawCircle(
      const Offset(0, 180),
      174,
      Paint()..color = const Color(0xFFF7C84E),
    );
    canvas.drawCircle(
      const Offset(0, 180),
      114,
      Paint()..color = const Color(0xFFD6505D),
    );
    // Razor-sharp symmetrical Deep Espresso concentric architectural arcs
    _drawRings(
      canvas,
      0,
      180,
      const [194, 214, 234],
      const Color(0xFF4A2B18).withValues(alpha: 0.65),
      2.0,
    );
    canvas.drawCircle(
      const Offset(0, 180),
      144,
      Paint()
        ..color = const Color(0xFFFFF5E0).withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    // Symmetrical subtle accents framing the arch
    canvas.drawCircle(const Offset(56, 180), 16, Paint()..color = const Color(0xFFF7C84E));
    _drawDots(canvas, 254, 150, 3, 4, 14, const Color(0xFFFFEAB0).withValues(alpha: 0.65), 2.2);
  }

  @override
  bool shouldRepaint(covariant HeroThemeArtPainter oldDelegate) =>
      oldDelegate.pack != pack ||
      oldDelegate.accentPrimary != accentPrimary ||
      oldDelegate.accentSecondary != accentSecondary ||
      oldDelegate.isRtl != isRtl;
}

// ── Shared pure-vector Canvas drawing primitives ──

void _fillRect(Canvas canvas, double x, double y, double w, double h, Color color, {Shader? shader}) {
  final paint = Paint()..color = color;
  if (shader != null) paint.shader = shader;
  canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint);
}

void _fillPath(Canvas canvas, Path path, Color color) {
  canvas.drawPath(path, Paint()..color = color);
}

void _fillPolygon(Canvas canvas, List<Offset> pts, Color color) {
  if (pts.isEmpty) return;
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length; i++) {
    path.lineTo(pts[i].dx, pts[i].dy);
  }
  path.close();
  canvas.drawPath(path, Paint()..color = color);
}

void _drawDots(Canvas canvas, double x0, double y0, int cols, int rows, double gap, Color color, double r) {
  final paint = Paint()..color = color;
  for (var row = 0; row < rows; row++) {
    for (var col = 0; col < cols; col++) {
      canvas.drawCircle(Offset(x0 + col * gap, y0 + row * gap), r, paint);
    }
  }
}

void _drawDiagDots(Canvas canvas, double x0, double y0, int countX, int countY, double gap, Color color, double r) {
  final paint = Paint()..color = color;
  for (var row = 0; row < countY; row++) {
    for (var col = 0; col < countX - row; col++) {
      canvas.drawCircle(
        Offset(x0 + col * gap + row * (gap * 0.5), y0 + row * gap * 0.86),
        r,
        paint,
      );
    }
  }
}

void _drawRings(Canvas canvas, double cx, double cy, List<double> radii, Color color, double sw) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = sw;
  for (final r in radii) {
    canvas.drawCircle(Offset(cx, cy), r, paint);
  }
}

void _drawStar4(Canvas canvas, double cx, double cy, double r, Color color) {
  final ir = r * 0.28;
  final path = Path()
    ..moveTo(cx, cy - r)
    ..quadraticBezierTo(cx + ir, cy - ir, cx + r, cy)
    ..quadraticBezierTo(cx + ir, cy + ir, cx, cy + r)
    ..quadraticBezierTo(cx - ir, cy + ir, cx - r, cy)
    ..quadraticBezierTo(cx - ir, cy - ir, cx, cy - r)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

void _drawDashedPath(Canvas canvas, Path path, Color color, double strokeWidth, double dash, double gap) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round;
  for (final metric in path.computeMetrics()) {
    var dist = 0.0;
    while (dist < metric.length) {
      final end = math.min(dist + dash, metric.length);
      canvas.drawPath(metric.extractPath(dist, end), paint);
      dist += dash + gap;
    }
  }
}
