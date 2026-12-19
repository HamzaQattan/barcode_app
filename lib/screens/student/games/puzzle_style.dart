import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_chrome.dart';

enum PuzzleStyle {
  mines(
    'minesweeper-cover.jpg',
    0xFFD8EEE5,
    0xFF173B38,
    0xFF126458,
    0xFFA8F1D9,
  ),
  hanoi('hanoi-cover.jpg', 0xFFF9E0D5, 0xFF4A3034, 0xFF913D38, 0xFFFFC5B5),
  sudoku('sudoku-cover.jpg', 0xFFF3DDEA, 0xFF472B42, 0xFF87365E, 0xFFFFCDE7);

  const PuzzleStyle(
    this.cover,
    this._lightPanel,
    this._darkPanel,
    this._lightInk,
    this._darkInk,
  );

  final String cover;
  final int _lightPanel;
  final int _darkPanel;
  final int _lightInk;
  final int _darkInk;

  Color panel(BuildContext context) => Color(
    Theme.of(context).brightness == Brightness.dark ? _darkPanel : _lightPanel,
  );

  Color ink(BuildContext context) => Color(
    Theme.of(context).brightness == Brightness.dark ? _darkInk : _lightInk,
  );
}

class PuzzleStage extends StatefulWidget {
  const PuzzleStage({
    super.key,
    required this.style,
    required this.children,
    this.title,
    this.celebrate = false,
    this.maxWidth = 480,
  });

  final PuzzleStyle style;
  final List<Widget> children;
  final String? title;
  final bool celebrate;
  final double maxWidth;

  @override
  State<PuzzleStage> createState() => _PuzzleStageState();
}

class _PuzzleStageState extends State<PuzzleStage> {
  late final ConfettiController _confetti = ConfettiController(
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(covariant PuzzleStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.celebrate && widget.celebrate) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _confetti.play();
      }
    } else if (oldWidget.celebrate && !widget.celebrate) {
      _confetti.stop();
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.title != null) AppScreenHeader(title: widget.title!),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(surface, widget.style.panel(context), 0.62)!,
                      surface,
                    ],
                    stops: const [0, 0.64],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: widget.maxWidth),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                        children: widget.children,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirection: math.pi / 2,
                blastDirectionality: BlastDirectionality.directional,
                emissionFrequency: 0.04,
                numberOfParticles: 12,
                maxBlastForce: 14,
                minBlastForce: 6,
                gravity: 0.24,
                minimumSize: const Size(6, 4),
                maximumSize: const Size(11, 7),
                colors: const [
                  AppTheme.petrol,
                  AppTheme.coral,
                  Color(0xFFDAA43A),
                  Color(0xFF4BA594),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PuzzleBanner extends StatelessWidget {
  const PuzzleBanner({
    super.key,
    required this.style,
    required this.label,
    required this.selector,
  });

  final PuzzleStyle style;
  final String label;
  final Widget selector;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = style.ink(context);
    return Card(
      margin: EdgeInsets.zero,
      color: style.panel(context),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final imageWidth = (constraints.maxWidth * 0.375).clamp(0.0, 152.0);
          return Stack(
            fit: StackFit.passthrough,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  12,
                  7,
                  imageWidth + 8,
                  7,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(
                      height: 44,
                      child: DropdownButtonHideUnderline(child: selector),
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                top: 0,
                bottom: 0,
                end: 0,
                width: imageWidth,
                child: Image.asset(
                  'assets/games/${style.cover}',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class PuzzleStat extends StatelessWidget {
  const PuzzleStat({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: Icon(
          icon,
          size: 15,
          color: DefaultTextStyle.of(context).style.color,
        ),
      ),
      const SizedBox(width: 4),
      Flexible(
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ],
  );
}
