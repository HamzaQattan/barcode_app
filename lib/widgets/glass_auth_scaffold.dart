import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_theme_pack.dart';
import 'app_chrome.dart';

enum GlassAuthPhase { idle, loading, success, welcomed }

/// Counts how many of the 4 password criteria are met:
/// lowercase, uppercase, digit, and at least 8 characters.
int countPasswordStrengthCriteria(String value) {
  var score = 0;
  if (RegExp(r'[a-z]').hasMatch(value)) score++;
  if (RegExp(r'[A-Z]').hasMatch(value)) score++;
  if (RegExp(r'\d').hasMatch(value)) score++;
  if (value.length >= 8) score++;
  return score;
}

/// 4-bar live password meter matching the web Glassy Login V1 meter.
/// All 4 bars fill up in emerald green once lowercase + uppercase + digit + >=8 chars are met.
class GlassPasswordMeter extends StatelessWidget {
  const GlassPasswordMeter({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final emptyColor = colors.onSurface.withValues(alpha: 0.14);
    const completeGreen = Color(0xFF16A34A);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final score = countPasswordStrengthCriteria(value.text);
        final complete = score == 4;
        final activeColor = complete ? completeGreen : colors.primary;

        return Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: Semantics(
            label: 'قوة كلمة المرور $score من 4',
            child: Row(
              key: const ValueKey('glass-pw-meter'),
              children: List.generate(4, (i) {
                final on = i < score;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: i == 3 ? 0 : 6,
                    ),
                    child: AnimatedContainer(
                      key: ValueKey('glass-pw-bar-$i-${on ? (complete ? 'full' : 'on') : 'off'}'),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: on ? 4.2 : 3.5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: on ? activeColor : emptyColor,
                        boxShadow: on
                            ? [
                                BoxShadow(
                                  color: activeColor.withValues(alpha: 0.35),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

/// Primary submit button that smoothly morphs into a 50x50 spinner circle,
/// then an emerald green circle with an animated drawn checkmark.
class GlassSubmitButton extends StatelessWidget {
  const GlassSubmitButton({
    super.key,
    required this.label,
    required this.phase,
    required this.checkProgress,
    required this.onPressed,
  });

  final String label;
  final GlassAuthPhase phase;
  final double checkProgress;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isMorph = phase != GlassAuthPhase.idle;
    final isSuccess =
        phase == GlassAuthPhase.success || phase == GlassAuthPhase.welcomed;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        return Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutBack,
            width: isMorph ? 50 : fullWidth,
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(isMorph ? 999 : 14),
              gradient: isSuccess
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF22C55E), Color(0xFF16A34A)],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [tokens.heroStart, tokens.heroEnd],
                    ),
              boxShadow: [
                BoxShadow(
                  color: (isSuccess ? const Color(0xFF16A34A) : tokens.heroStart)
                      .withValues(alpha: 0.38),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(isMorph ? 999 : 14),
                onTap: phase == GlassAuthPhase.idle ? onPressed : null,
                child: Center(
                  child: switch (phase) {
                    GlassAuthPhase.idle => Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    GlassAuthPhase.loading => const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    GlassAuthPhase.success || GlassAuthPhase.welcomed =>
                      CustomPaint(
                        size: const Size(24, 24),
                        painter: _AnimatedCheckPainter(
                          progress: checkProgress.clamp(0.0, 1.0),
                        ),
                      ),
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AnimatedCheckPainter extends CustomPainter {
  const _AnimatedCheckPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.20, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.74)
      ..lineTo(size.width * 0.80, size.height * 0.30);

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final drawn = metric.extractPath(0, metric.length * progress);

    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(drawn, paint);
  }

  @override
  bool shouldRepaint(_AnimatedCheckPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Secondary frosted glass pill button matching the Web Glassy Login bottom pills.
class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.solid = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: solid
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.heroStart, tokens.heroEnd],
              )
            : null,
        color: solid
            ? null
            : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.64)),
        border: solid
            ? null
            : Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.62),
              ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: solid ? Colors.white : colors.onSurface,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-bleed portrait Glassy Login / Register scaffold with:
/// - Theme-matched 9:16 3D studio-orb backdrop (Light & Dark)
/// - Floating frosted back button & barcode wordmark pill
/// - Frosted blur card (`BackdropFilter`) with tactile error shake
/// - True 3D perspective flip (`rotateY(pi)`) into the Welcome greeting face
class GlassAuthScaffold extends StatefulWidget {
  const GlassAuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.formKey,
    required this.formFields,
    required this.submitLabel,
    required this.onSubmit,
    required this.phase,
    required this.celebration,
    required this.welcomeTitle,
    required this.welcomeSubtitle,
    required this.welcomeRoleLabel,
    required this.onFinishNow,
    this.errorMessage,
    this.shakeTick = 0,
    this.footer,
    this.maxWidth = 440,
  });

  final String title;
  final String subtitle;
  final GlobalKey<FormState> formKey;
  final List<Widget> formFields;
  final String submitLabel;
  final VoidCallback onSubmit;
  final GlassAuthPhase phase;
  final Animation<double> celebration;
  final String welcomeTitle;
  final String welcomeSubtitle;
  final String welcomeRoleLabel;
  final VoidCallback onFinishNow;
  final String? errorMessage;
  final int shakeTick;
  final Widget? footer;
  final double maxWidth;

  @override
  State<GlassAuthScaffold> createState() => _GlassAuthScaffoldState();
}

class _GlassAuthScaffoldState extends State<GlassAuthScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant GlassAuthScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shakeTick != oldWidget.shakeTick && widget.shakeTick > 0) {
      _shakeController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  String _backdropAsset(AppThemePack pack, bool isDark) =>
      'assets/images/login/${pack.id}${isDark ? '_dark' : ''}.png';

  Color _glassCardColor(AppThemePack pack, bool isDark) {
    if (isDark) {
      return switch (pack) {
        AppThemePack.studio => const Color(0x940B1C1F),
        AppThemePack.coastal => const Color(0x960E1C24),
        AppThemePack.terracotta => const Color(0x961F1611),
        AppThemePack.coral => const Color(0x96241317),
      };
    }
    return switch (pack) {
      AppThemePack.studio => const Color(0x96F6FEFD),
      AppThemePack.coastal => const Color(0x99FCFAF6),
      AppThemePack.terracotta => const Color(0x96FEF8F3),
      AppThemePack.coral => const Color(0x96FFF6F7),
    };
  }

  Color _glassBorderColor(AppThemePack pack, bool isDark) {
    if (isDark) {
      return switch (pack) {
        AppThemePack.studio => const Color(0x2EA4F5F0),
        AppThemePack.coastal => const Color(0x2EF5C84B),
        AppThemePack.terracotta => const Color(0x2EF0C29F),
        AppThemePack.coral => const Color(0x2EFFD2D8),
      };
    }
    return Colors.white.withValues(alpha: 0.72);
  }

  ThemeData _glassInputTheme(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final fill = isDark
        ? const Color(0x94081417)
        : Colors.white.withValues(alpha: 0.76);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.65);

    const radius = BorderRadius.all(Radius.circular(14));
    return theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: fill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: borderColor, width: 1.3),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: borderColor, width: 1.3),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.error, width: 1.8),
        ),
      ),
    );
  }

  String _initials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'م';
    final parts = clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) return '${parts[0][0]} ${parts[1][0]}';
    return clean.substring(0, math.min(2, clean.length));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final isDark = theme.brightness == Brightness.dark;
    final canPop = widget.phase == GlassAuthPhase.idle;
    final cardBg = _glassCardColor(tokens.pack, isDark);
    final cardBorder = _glassBorderColor(tokens.pack, isDark);

    return PopScope(
      canPop: canPop,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed portrait 3D studio-orb backdrop (isolated in RepaintBoundary + exact cacheWidth)
            Positioned.fill(
              child: RepaintBoundary(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 450),
                  child: Image.asset(
                    _backdropAsset(tokens.pack, isDark),
                    key: ValueKey('${tokens.pack.id}_$isDark'),
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    cacheWidth: (MediaQuery.sizeOf(context).width *
                            MediaQuery.devicePixelRatioOf(context))
                        .round()
                        .clamp(360, 1200),
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            tokens.heroStart
                                .withValues(alpha: isDark ? 0.55 : 0.25),
                            colors.surface,
                            tokens.heroEnd
                                .withValues(alpha: isDark ? 0.72 : 0.42),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Soft atmospheric vignette
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.15),
                      radius: 1.15,
                      colors: [
                        Colors.white.withValues(alpha: isDark ? 0.02 : 0.08),
                        Colors.black.withValues(alpha: isDark ? 0.30 : 0.08),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Foreground layout
            SafeArea(
              child: Column(
                children: [
                  // Minimal floating glass top bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: SizedBox(
                      height: 46,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Navigator.of(context).canPop()
                                ? _GlassCircleButton(
                                    isDark: isDark,
                                    onPressed: canPop
                                        ? () => Navigator.of(context).maybePop()
                                        : null,
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      size: 20,
                                      color: colors.onSurface,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xCC0E161A)
                                  : Colors.white.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : Colors.white.withValues(alpha: 0.82),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.28 : 0.08,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: barcodeWordmark(),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Centered scrollable 3D Flip Frosted Glass Card
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: widget.maxWidth),
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              widget.celebration,
                              _shakeController,
                            ]),
                            builder: (context, _) {
                              final t = widget.celebration.value;
                              final checkProgress =
                                  const Interval(0.0, 0.24, curve: Curves.easeOut)
                                      .transform(t);
                              final flipValue = const Interval(
                                0.26,
                                0.66,
                                curve: Curves.easeInOutCubic,
                              ).transform(t);
                              final welcomeProgress = const Interval(
                                0.60,
                                1.0,
                                curve: Curves.easeOutCubic,
                              ).transform(t);

                              final angle = flipValue * math.pi;
                              final showingBack = angle > math.pi / 2;
                              final shakeX = _shakeController.isAnimating
                                  ? math.sin(_shakeController.value * math.pi * 4) *
                                        (1 - _shakeController.value) *
                                        8
                                  : 0.0;

                              final matrix = Matrix4.identity()
                                ..setEntry(3, 2, 0.0012)
                                ..rotateY(angle);

                              return Transform.translate(
                                offset: Offset(shakeX, 0),
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: matrix,
                                  child: showingBack
                                      ? Transform(
                                          alignment: Alignment.center,
                                          transform: Matrix4.rotationY(math.pi),
                                          child: _buildGlassSurface(
                                            cardBg: cardBg,
                                            cardBorder: cardBorder,
                                            isDark: isDark,
                                            child: _buildWelcomeBackFace(
                                              context,
                                              tokens: tokens,
                                              isDark: isDark,
                                              progress: welcomeProgress,
                                            ),
                                          ),
                                        )
                                      : _buildGlassSurface(
                                          cardBg: cardBg,
                                          cardBorder: cardBorder,
                                          isDark: isDark,
                                          child: _buildFrontFormFace(
                                            context,
                                            tokens: tokens,
                                            checkProgress: checkProgress,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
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
    );
  }

  Widget _buildGlassSurface({
    required Color cardBg,
    required Color cardBorder,
    required bool isDark,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
            blurRadius: 36,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: cardBorder, width: 1.15),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildFrontFormFace(
    BuildContext context, {
    required AppThemeTokens tokens,
    required double checkProgress,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final errorText = widget.errorMessage;

    return Theme(
      data: _glassInputTheme(context),
      child: Form(
        key: widget.formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Rounded-square Option D brand emblem tile (4 bars + luminous golden scan beam)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tokens.heroStart, tokens.heroEnd],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.heroStart.withValues(alpha: 0.36),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _brandBar(3.2, Colors.white),
                        const SizedBox(width: 2.8),
                        _brandBar(1.8, Colors.white.withValues(alpha: 0.92)),
                        const SizedBox(width: 2.8),
                        _brandBar(4.0, Colors.white),
                        const SizedBox(width: 2.8),
                        _brandBar(3.2, tokens.wordmarkAccent),
                      ],
                    ),
                    Container(
                      width: 34,
                      height: 2.4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFF6BE3E),
                            Color(0xFFFFF3B8),
                            Color(0xFFF6BE3E),
                          ],
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0xD9F6BE3E),
                            blurRadius: 7,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: errorText == null || errorText.isEmpty
                  ? const SizedBox(height: 18)
                  : Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colors.errorContainer.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colors.error.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Text(
                          errorText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
            ),
            ...widget.formFields,
            const SizedBox(height: 20),
            GlassSubmitButton(
              label: widget.submitLabel,
              phase: widget.phase,
              checkProgress: checkProgress,
              onPressed: widget.onSubmit,
            ),
            if (widget.footer != null) ...[
              const SizedBox(height: 18),
              widget.footer!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeBackFace(
    BuildContext context, {
    required AppThemeTokens tokens,
    required bool isDark,
    required double progress,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final avatarScale = 0.82 + 0.18 * Curves.easeOutBack.transform(
      (progress * 1.6).clamp(0.0, 1.0),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.scale(
            scale: avatarScale,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [tokens.heroStart, tokens.heroEnd],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.heroStart.withValues(alpha: 0.42),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      _initials(widget.welcomeTitle),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: -2,
                  end: -2,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF101A1D) : Colors.white,
                        width: 2.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            widget.welcomeTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.welcomeSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 200,
              height: 4,
              color: colors.onSurface.withValues(alpha: 0.12),
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: [colors.primary, const Color(0xFF16A34A)],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: GlassPillButton(
                  label: 'الانتقال الآن',
                  solid: true,
                  onPressed: widget.onFinishNow,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassPillButton(
                  label: widget.welcomeRoleLabel,
                  onPressed: null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _brandBar(double width, Color color) => Container(
    width: width,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _GlassCircleButton extends StatelessWidget {
  const _GlassCircleButton({
    required this.isDark,
    required this.onPressed,
    required this.child,
  });

  final bool isDark;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isDark
          ? const Color(0xCC0E161A)
          : Colors.white.withValues(alpha: 0.78),
      elevation: 0,
      shape: CircleBorder(
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.82),
        ),
      ),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(width: 40, height: 40, child: Center(child: child)),
      ),
    );
  }
}

/// Subtle hairline divider with centered Arabic text inside the glass card.
class GlassAuthDivider extends StatelessWidget {
  const GlassAuthDivider({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final line = colors.onSurface.withValues(alpha: 0.14);
    return Row(
      children: [
        Expanded(child: Divider(color: line, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(child: Divider(color: line, height: 1)),
      ],
    );
  }
}
