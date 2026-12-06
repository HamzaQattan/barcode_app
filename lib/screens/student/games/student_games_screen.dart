import 'package:flutter/material.dart';

import 'hanoi_screen.dart';
import 'minesweeper_screen.dart';
import 'sudoku_screen.dart';

class StudentGamesScreen extends StatelessWidget {
  const StudentGamesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ألعاب')),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _GameCard(
                        name: 'كاسحة الألغام',
                        detail: 'اكشف الخانات',
                        artwork: _GameArtwork.minesweeper,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const MinesweeperScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _GameCard(
                        name: 'برج هانوي',
                        detail: 'انقل الأقراص',
                        artwork: _GameArtwork.hanoi,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const HanoiScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _GameCard(
                      name: 'سودوكو',
                      detail: 'أكمل الشبكة',
                      artwork: _GameArtwork.sudoku,
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const SudokuScreen()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _GameArtwork {
  minesweeper(
    'minesweeper-cover.jpg',
    0xFFE0F3EF,
    0xFF124C4D,
    0xFF153C3C,
    0xFFD7F0E9,
  ),
  hanoi('hanoi-cover.jpg', 0xFFFFE6DF, 0xFF822727, 0xFF572E2D, 0xFFFFE1D9),
  sudoku('sudoku-cover.jpg', 0xFFF9E1EA, 0xFF68344A, 0xFF492A3B, 0xFFFFE0EF);

  const _GameArtwork(
    this.fileName,
    this.lightSurface,
    this.lightText,
    this.darkSurface,
    this.darkText,
  );

  final String fileName;
  final int lightSurface;
  final int lightText;
  final int darkSurface;
  final int darkText;

  String get asset => 'assets/games/$fileName';
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.name,
    required this.detail,
    required this.artwork,
    required this.onTap,
  });

  final String name;
  final String detail;
  final _GameArtwork artwork;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = Color(dark ? artwork.darkSurface : artwork.lightSurface);
    final foreground = Color(dark ? artwork.darkText : artwork.lightText);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: foreground.withValues(alpha: 0.22)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.asset(
                artwork.asset,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: foreground,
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
}
