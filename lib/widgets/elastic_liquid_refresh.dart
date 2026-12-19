import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const double _kDragContainerExtentPercentage = 0.28;
const double _kDragSizeFactorLimit = 1.65;

enum _RefreshMode { drag, armed, snap, refresh, done, canceled }

/// Enhanced liquid pull-to-refresh widget featuring:
/// - Touch-side responsive bulge that grows toward the user's finger X position.
/// - Extra-elastic underdamped wave rebound when released.
/// - Clean rotating circular curved refresh arrow (no jumping droplet).
class ElasticLiquidRefresh extends StatefulWidget {
  const ElasticLiquidRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
    this.color,
    this.backgroundColor,
    this.height = 104.0,
    this.borderWidth = 2.6,
  });

  final Widget child;
  final Future<void> Function() onRefresh;
  final Color? color;
  final Color? backgroundColor;
  final double height;
  final double borderWidth;

  @override
  State<ElasticLiquidRefresh> createState() => _ElasticLiquidRefreshState();
}

class _ElasticLiquidRefreshState extends State<ElasticLiquidRefresh>
    with TickerProviderStateMixin {
  late final AnimationController _positionController;
  late final AnimationController _springController;
  late final AnimationController _progressController;
  late final AnimationController _disappearController;

  late final Animation<double> _springWave;
  late final Animation<double> _spinnerRotate;
  late final Animation<double> _iconFade;

  final GlobalKey _childKey = GlobalKey();
  final GlobalKey _containerKey = GlobalKey();

  _RefreshMode? _mode;
  Future<void>? _pendingRefresh;
  double? _dragOffset;
  double _touchX = 0.5;
  double _releaseTouchX = 0.5;

  @override
  void initState() {
    super.initState();

    _positionController = AnimationController(vsync: this);

    // Underdamped rubbery wave rebound (visibly oscillates with elastic energy)
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 980),
    );
    _springWave = CurvedAnimation(
      parent: _springController,
      curve: const _RubberyBounceCurve(),
    );

    // Smooth continuous rotation for the circular curved arrow while refreshing
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _spinnerRotate = Tween<double>(begin: 0.0, end: 1.0).animate(
      _progressController,
    );

    // Crisp exit fade & scale-down
    _disappearController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _iconFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _disappearController, curve: Curves.easeIn),
    );
  }

  @override
  void dispose() {
    _positionController.dispose();
    _springController.dispose();
    _progressController.dispose();
    _disappearController.dispose();
    super.dispose();
  }

  void _updateTouchX(Offset globalPosition) {
    final box = _containerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || box.size.width <= 0) return;
    final local = box.globalToLocal(globalPosition);
    final next = (local.dx / box.size.width).clamp(0.12, 0.88);
    if ((next - _touchX).abs() > 0.004) {
      if (_mode == _RefreshMode.drag || _mode == _RefreshMode.armed) {
        setState(() => _touchX = next);
      } else {
        _touchX = next;
      }
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification &&
        notification.metrics.extentBefore == 0.0 &&
        _mode == null &&
        _start(notification.metrics.axisDirection)) {
      _mode = _RefreshMode.drag;
      return false;
    }

    if (_mode == null) return false;

    if (notification is ScrollUpdateNotification) {
      if (_mode == _RefreshMode.drag || _mode == _RefreshMode.armed) {
        if (notification.metrics.extentBefore > 0.0) {
          _dismiss(_RefreshMode.canceled);
        } else {
          final delta = notification.scrollDelta ?? 0.0;
          if (delta < 0) {
            final wasZero = (_dragOffset ?? 0.0) <= 0.0;
            _dragOffset = (_dragOffset ?? 0.0) - delta;
            _checkDragOffset(notification.metrics.viewportDimension);
            if (wasZero) setState(() {});
          } else if (delta > 0) {
            if ((_dragOffset ?? 0.0) > 0.0) {
              _dragOffset = math.max(0.0, (_dragOffset ?? 0.0) - delta);
              _checkDragOffset(notification.metrics.viewportDimension);
              if (_dragOffset == 0.0 && _mode == _RefreshMode.drag) {
                setState(() {
                  _mode = null;
                  _dragOffset = null;
                });
              }
            } else {
              // User is scrolling down, never show the top refresh line
              _mode = null;
              _dragOffset = null;
            }
          }
        }
      }
    } else if (notification is OverscrollNotification) {
      if (_mode == _RefreshMode.drag || _mode == _RefreshMode.armed) {
        if (notification.overscroll < 0) {
          // Leading (top) overscroll only: user is pulling down from the top
          final wasZero = (_dragOffset ?? 0.0) <= 0.0;
          _dragOffset = (_dragOffset ?? 0.0) - notification.overscroll / 1.85;
          _checkDragOffset(notification.metrics.viewportDimension);
          if (wasZero) setState(() {});
        } else if (notification.overscroll > 0) {
          // Trailing (bottom) overscroll: never show or activate top refresh line
          if ((_dragOffset ?? 0.0) > 0.0) {
            _dragOffset = math.max(
              0.0,
              (_dragOffset ?? 0.0) - notification.overscroll / 1.85,
            );
            _checkDragOffset(notification.metrics.viewportDimension);
          }
          if ((_dragOffset ?? 0.0) <= 0.0 && _mode == _RefreshMode.drag) {
            setState(() {
              _mode = null;
              _dragOffset = null;
            });
          }
        }
      }
    } else if (notification is ScrollEndNotification) {
      switch (_mode) {
        case _RefreshMode.armed:
          _launchRefresh();
        case _RefreshMode.drag:
          if ((_dragOffset ?? 0.0) <= 0.0) {
            _mode = null;
            _dragOffset = null;
          } else {
            _dismiss(_RefreshMode.canceled);
          }
        case _RefreshMode.snap:
        case _RefreshMode.refresh:
        case _RefreshMode.done:
        case _RefreshMode.canceled:
        case null:
          break;
      }
    }
    return false;
  }

  bool _handleGlowNotification(OverscrollIndicatorNotification notification) {
    if (notification.depth != 0 || !notification.leading) return false;
    if (_mode == _RefreshMode.drag || _mode == _RefreshMode.armed) {
      notification.disallowIndicator();
      return true;
    }
    return false;
  }

  bool _start(AxisDirection direction) {
    if (direction != AxisDirection.down) return false;
    _dragOffset = 0.0;
    _positionController.value = 0.0;
    _springController.value = 0.0;
    _disappearController.value = 0.0;
    return true;
  }

  void _checkDragOffset(double containerExtent) {
    final raw =
        (_dragOffset ?? 0.0) /
        (containerExtent * _kDragContainerExtentPercentage);
    final nextValue = _mode == _RefreshMode.armed
        ? math.max(raw, 1.0 / _kDragSizeFactorLimit)
        : raw;
    _positionController.value = nextValue.clamp(0.0, 1.0);
    if (_mode == _RefreshMode.drag && _positionController.value >= 0.62) {
      _mode = _RefreshMode.armed;
    }
  }

  void _launchRefresh() {
    assert(_mode == _RefreshMode.armed);
    _releaseTouchX = _touchX;
    setState(() => _mode = _RefreshMode.snap);

    _springController.forward(from: 0.0);
    _disappearController.value = 0.0;
    _progressController.repeat();

    _positionController
        .animateTo(
          1.0 / _kDragSizeFactorLimit,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (!mounted || _mode != _RefreshMode.snap) return;
          setState(() => _mode = _RefreshMode.refresh);
          final future = widget.onRefresh();
          _pendingRefresh = future;
          future.whenComplete(() {
            if (mounted && _pendingRefresh == future) {
              _finishRefresh();
            }
          });
        });
  }

  Future<void> _finishRefresh() async {
    if (!mounted) return;
    setState(() => _mode = _RefreshMode.done);
    _progressController.stop();
    await _disappearController.forward(from: 0.0);
    if (!mounted) return;
    await _positionController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeInOutCubic,
    );
    if (!mounted) return;
    setState(() {
      _mode = null;
      _dragOffset = null;
      _pendingRefresh = null;
    });
  }

  Future<void> _dismiss(_RefreshMode nextMode) async {
    if (!mounted) return;
    setState(() => _mode = nextMode);
    await _positionController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || _mode != nextMode) return;
    setState(() {
      _mode = null;
      _dragOffset = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final waveColor = widget.color ?? colors.primary;
    final indicatorColor = widget.backgroundColor ?? colors.surfaceContainerLow;
    final height = widget.height;

    final scrollable = NotificationListener<ScrollNotification>(
      key: _childKey,
      onNotification: _handleScrollNotification,
      child: NotificationListener<OverscrollIndicatorNotification>(
        onNotification: _handleGlowNotification,
        child: widget.child,
      ),
    );

    final showOverlay = _mode != null &&
        !(_mode == _RefreshMode.drag && (_dragOffset ?? 0.0) <= 0.0);

    return Listener(
      key: _containerKey,
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => _updateTouchX(event.position),
      onPointerMove: (event) => _updateTouchX(event.position),
      child: !showOverlay
          ? scrollable
          : Stack(
              children: [
                AnimatedBuilder(
                  animation: Listenable.merge([
                    _positionController,
                    _springController,
                  ]),
                  child: scrollable,
                  builder: (context, child) {
                    final stretch = _positionController.value;
                    final elasticOffset =
                        (_mode == _RefreshMode.snap ||
                                _mode == _RefreshMode.refresh)
                            ? _springWave.value * 10.0
                            : 0.0;
                    return Transform.translate(
                      offset: Offset(
                        0.0,
                        (stretch * height * 1.35 + elasticOffset).clamp(
                          0.0,
                          height * 1.8,
                        ),
                      ),
                      child: child,
                    );
                  },
                ),
                // Touch-responsive elastic liquid wave layer
                AnimatedBuilder(
                  animation: Listenable.merge([
                    _positionController,
                    _springController,
                  ]),
                  builder: (context, _) {
                    final pull = _positionController.value;
                    final isDragging =
                        _mode == _RefreshMode.drag ||
                        _mode == _RefreshMode.armed;

                    final activeApexX = isDragging
                        ? _touchX
                        : _lerpDouble(
                            _releaseTouchX,
                            0.5,
                            Curves.easeOutCubic.transform(
                              (_springController.value * 1.4).clamp(0.0, 1.0),
                            ),
                          );

                    final double curveHeight;
                    if (isDragging) {
                      curveHeight = height * 0.78 * pull;
                    } else if (_mode == _RefreshMode.canceled) {
                      curveHeight = height * 0.45 * pull;
                    } else {
                      curveHeight = height * 0.72 * _springWave.value;
                    }

                    if (isDragging && pull <= 0.001) {
                      return const SizedBox.shrink();
                    }

                    final baseHeight = isDragging
                        ? height * pull
                        : height * (pull * _kDragSizeFactorLimit).clamp(0.0, 1.0);

                    return ClipPath(
                      clipper: _TouchElasticWaveClipper(
                        baseHeight: baseHeight,
                        curveHeight: curveHeight,
                        apexFraction: activeApexX,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: height * 1.85,
                        child: ColoredBox(color: waveColor),
                      ),
                    );
                  },
                ),
                // Rotating circular curved arrow centered cleanly inside the header
                SizedBox(
                  height: height,
                  width: double.infinity,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _positionController,
                      _springController,
                      _progressController,
                      _disappearController,
                    ]),
                    builder: (context, _) {
                      final pull = _positionController.value;
                      final isDragging =
                          _mode == _RefreshMode.drag ||
                          _mode == _RefreshMode.armed;

                      final double opacity;
                      final double scale;
                      final double angle;

                      if (isDragging) {
                        final reveal = ((pull - 0.16) / 0.46).clamp(0.0, 1.0);
                        opacity = reveal;
                        scale = 0.65 + 0.35 * reveal;
                        angle = pull * math.pi * 1.5;
                      } else if (_mode == _RefreshMode.canceled) {
                        opacity = (pull * 1.5).clamp(0.0, 1.0);
                        scale = 0.75 + 0.25 * opacity;
                        angle = pull * math.pi;
                      } else if (_mode == _RefreshMode.done) {
                        opacity = _iconFade.value;
                        scale = 0.65 + 0.35 * _iconFade.value;
                        angle = _spinnerRotate.value * 2 * math.pi;
                      } else {
                        opacity = 1.0;
                        scale = 1.0;
                        angle = _spinnerRotate.value * 2 * math.pi;
                      }

                      if (opacity <= 0.01) return const SizedBox.shrink();

                      final xFraction = isDragging
                          ? _touchX
                          : _lerpDouble(
                              _releaseTouchX,
                              0.5,
                              Curves.easeOutCubic.transform(
                                (_springController.value * 1.4).clamp(0.0, 1.0),
                              ),
                            );
                      final xAlign = (xFraction * 2.0) - 1.0;

                      return Align(
                        alignment: Alignment(xAlign, 0.0),
                        child: Opacity(
                          opacity: opacity,
                          child: Transform.scale(
                            scale: scale,
                            child: Transform.rotate(
                              angle: angle,
                              child: CustomPaint(
                                size: const Size.square(32),
                                painter: _CurvedRefreshArrowPainter(
                                  color: indicatorColor,
                                  strokeWidth: widget.borderWidth,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

double _lerpDouble(double a, double b, double t) => a + (b - a) * t;

/// Underdamped elastic curve producing unmistakable rubbery rebound ripples
/// from +1.0 (stretched downward) past 0.0 into negative (taut upward arch)
/// and oscillating smoothly to rest.
class _RubberyBounceCurve extends Curve {
  const _RubberyBounceCurve();

  @override
  double transformInternal(double t) {
    return math.exp(-3.4 * t) * math.cos(3.5 * math.pi * t);
  }
}

/// Asymmetric liquid wave clipper whose bulge follows the user's touch X
/// position with deep rubbery elasticity.
class _TouchElasticWaveClipper extends CustomClipper<Path> {
  const _TouchElasticWaveClipper({
    required this.baseHeight,
    required this.curveHeight,
    required this.apexFraction,
  });

  final double baseHeight;
  final double curveHeight;
  final double apexFraction;

  @override
  Path getClip(Size size) {
    final path = Path();
    final w = size.width;
    final clampedBase = baseHeight.clamp(0.0, size.height);
    final maxDown = size.height - clampedBase;
    final clampedCurve = curveHeight.clamp(-clampedBase * 0.72, maxDown);
    final apexX = (w * apexFraction).clamp(w * 0.12, w * 0.88);
    final bellyY = clampedBase + clampedCurve;

    path
      ..lineTo(0.0, clampedBase)
      ..cubicTo(
        apexX * 0.38,
        clampedBase + clampedCurve * 0.85,
        apexX * 0.72,
        bellyY,
        apexX,
        bellyY,
      )
      ..cubicTo(
        apexX + (w - apexX) * 0.28,
        bellyY,
        apexX + (w - apexX) * 0.62,
        clampedBase + clampedCurve * 0.85,
        w,
        clampedBase,
      )
      ..lineTo(w, 0.0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _TouchElasticWaveClipper oldClipper) =>
      oldClipper.baseHeight != baseHeight ||
      oldClipper.curveHeight != curveHeight ||
      oldClipper.apexFraction != apexFraction;
}

/// Paints a crisp circular curved arrow looping around itself.
class _CurvedRefreshArrowPainter extends CustomPainter {
  const _CurvedRefreshArrowPainter({
    required this.color,
    required this.strokeWidth,
  });

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.36;
    const startAngle = -math.pi * 0.35;
    const sweepAngle = math.pi * 1.62; // ~292 degrees looping around itself

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );

    // Arrowhead at the leading tip of the curved arc
    final endAngle = startAngle + sweepAngle;
    final tip = Offset(
      center.dx + radius * math.cos(endAngle),
      center.dy + radius * math.sin(endAngle),
    );
    // Tangent pointing forward clockwise along the circle
    final tangentAngle = endAngle + math.pi / 2;
    const headLen = 7.2;
    const headSpread = 0.62;

    final wing1 = Offset(
      tip.dx - headLen * math.cos(tangentAngle - headSpread),
      tip.dy - headLen * math.sin(tangentAngle - headSpread),
    );
    final wing2 = Offset(
      tip.dx - headLen * math.cos(tangentAngle + headSpread),
      tip.dy - headLen * math.sin(tangentAngle + headSpread),
    );

    final headPath = Path()
      ..moveTo(wing1.dx, wing1.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(wing2.dx, wing2.dy);

    canvas.drawPath(
      headPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvedRefreshArrowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}
