import 'package:flutter/material.dart';

import '../../../widgets/app_chrome.dart';
import 'hanoi_screen.dart';
import 'minesweeper_screen.dart';
import 'sudoku_screen.dart';

class StudentGamesScreen extends StatelessWidget {
  const StudentGamesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: barcodeAppBar(),
    body: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppScreenHeader(title: 'ألعاب'),
          Expanded(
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
                          const SizedBox(width: 12),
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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _GameCard(
                            name: 'سودوكو',
                            detail: 'أكمل الشبكة',
                            artwork: _GameArtwork.sudoku,
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => const SudokuScreen(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: SizedBox.shrink()),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

enum _GameArtwork {
  minesweeper(
    'minesweeper-cover.jpg',
    0xFFE2F2EE,
    0xFF104344,
    0xFF153839,
    0xFFD7F0E9,
  ),
  hanoi('hanoi-cover.jpg', 0xFFFCE6DF, 0xFF7B2626, 0xFF4C2828, 0xFFFFE1D9),
  sudoku('sudoku-cover.jpg', 0xFFF6E2EB, 0xFF632D45, 0xFF432436, 0xFFFFE0EF);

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
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: foreground.withValues(alpha: 0.16)),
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
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 13),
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
                      color: foreground.withValues(alpha: 0.82),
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
