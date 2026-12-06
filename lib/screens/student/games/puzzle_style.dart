import 'package:flutter/material.dart';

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

class PuzzleStage extends StatelessWidget {
  const PuzzleStage({
    super.key,
    required this.style,
    required this.children,
    this.maxWidth = 480,
  });

  final PuzzleStyle style;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(surface, style.panel(context), 0.62)!, surface],
          stops: const [0, 0.64],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              children: children,
            ),
          ),
        ),
      ),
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
