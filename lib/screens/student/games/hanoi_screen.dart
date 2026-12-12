import 'package:flutter/material.dart';

import '../../../widgets/app_chrome.dart';
import 'hanoi_game.dart';
import 'puzzle_style.dart';
import 'puzzle_support.dart';

class HanoiScreen extends StatefulWidget {
  const HanoiScreen({super.key});

  @override
  State<HanoiScreen> createState() => _HanoiScreenState();
}

class _HanoiScreenState extends State<HanoiScreen> {
  final _clock = PuzzleClock();
  var _game = HanoiGame(HanoiGame.minDisks);
  int? _selectedPeg;
  bool _madeMistake = false;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _tapPeg(int peg) {
    if (_game.isWon) return;
    final source = _selectedPeg;
    setState(() {
      _madeMistake = false;
      if (source == peg) {
        _selectedPeg = null;
        return;
      }
      if (source == null) {
        if (_game.disksOn(peg).isEmpty) {
          _madeMistake = true;
        } else {
          _selectedPeg = peg;
        }
        return;
      }
      if (!_game.move(source, peg)) {
        _madeMistake = true;
        return;
      }
      if (_game.moves == 1) _clock.start();
      if (_game.isWon) _clock.finish();
      _selectedPeg = null;
    });
  }

  Future<void> _newRound(int diskCount) async {
    if (_game.moves > 0 && !_game.isWon) {
      final confirmed = await confirmPuzzleRestart(context);
      if (!mounted || !confirmed) return;
    }
    _clock.reset();
    setState(() {
      _game = HanoiGame(diskCount);
      _selectedPeg = null;
      _madeMistake = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const style = PuzzleStyle.hanoi;
    return Scaffold(
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            tooltip: 'طريقة اللعب',
            icon: const Icon(Icons.help_outline),
            onPressed: () => showPuzzleRules(
              context,
              'انقل كل الأقراص من برج البداية إلى برج الهدف. '
              'اضغط برجاً لاختيار قرصه العلوي ثم اضغط برج الوصول. '
              'يمكنك استخدام البرج الأوسط، ولا يمكن وضع قرص أكبر فوق قرص أصغر.',
            ),
          ),
          IconButton(
            tooltip: 'جولة جديدة',
            icon: const Icon(Icons.restart_alt),
            onPressed: () => _newRound(_game.diskCount),
          ),
        ],
      ),
      body: PuzzleStage(
        style: style,
        title: 'برج هانوي',
        celebrate: _game.isWon,
        children: [
          PuzzleBanner(
            style: style,
            label: 'عدد الأقراص',
            selector: DropdownButton<int>(
              isExpanded: true,
              value: _game.diskCount,
              items: [
                for (
                  var count = HanoiGame.minDisks;
                  count <= HanoiGame.maxDisks;
                  count++
                )
                  DropdownMenuItem(value: count, child: Text('$count')),
              ],
              onChanged: (count) {
                if (count != null && count != _game.diskCount) {
                  _newRound(count);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: style.panel(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: style.ink(context)),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    PuzzleStat(
                      icon: Icons.swap_horiz,
                      text: 'الحركات ${_game.moves}',
                    ),
                    PuzzleStat(
                      icon: Icons.bolt,
                      text: 'الأقل ${_game.minimumMoves}',
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: _clock.elapsed,
                      builder: (_, seconds, _) => PuzzleStat(
                        icon: Icons.timer_outlined,
                        text: puzzleTimeLabel(seconds),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: style.panel(context),
              border: Border.all(
                color: style.ink(context).withValues(alpha: 0.30),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  for (var peg = 0; peg < HanoiGame.pegCount; peg++)
                    Expanded(
                      child: _HanoiPeg(
                        key: ValueKey('hanoi-peg-$peg'),
                        label: switch (peg) {
                          HanoiGame.start => 'البداية',
                          HanoiGame.target => 'الهدف',
                          _ => 'الوسط',
                        },
                        disks: _game.disksOn(peg),
                        diskCount: _game.diskCount,
                        selected: _selectedPeg == peg,
                        isTarget: peg == HanoiGame.target,
                        isStart: peg == HanoiGame.start,
                        onTap: _game.isWon ? null : () => _tapPeg(peg),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_game.isWon || _madeMistake)
            PuzzleNotice(
              message: _game.isWon
                  ? puzzleVictoryMessage(_clock.seconds)
                  : puzzleMistakeMessage,
              won: _game.isWon,
            )
          else
            Center(
              child: PuzzleStat(
                icon: Icons.touch_app_outlined,
                text: _selectedPeg == null
                    ? 'اختر برجاً لرفع قرصه العلوي.'
                    : 'اختر البرج الذي تريد وضع القرص عليه.',
              ),
            ),
        ],
      ),
    );
  }
}

class _HanoiPeg extends StatelessWidget {
  const _HanoiPeg({
    super.key,
    required this.label,
    required this.disks,
    required this.diskCount,
    required this.selected,
    required this.isTarget,
    required this.isStart,
    required this.onTap,
  });

  static const _diskColors = [
    Color(0xFFFFB19D),
    Color(0xFF227787),
    Color(0xFFBA4D45),
    Color(0xFFF9CB92),
    Color(0xFF7C3A57),
    Color(0xFF72B7AA),
    Color(0xFFEB856D),
    Color(0xFF184756),
  ];

  final String label;
  final List<int> disks;
  final int diskCount;
  final bool selected;
  final bool isTarget;
  final bool isStart;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final coral = PuzzleStyle.hanoi.ink(context);
    final surface = selected
        ? dark
              ? const Color(0xFF70443E)
              : const Color(0xFFFFC5B3)
        : isTarget
        ? colors.primaryContainer
        : colors.surface;
    final foreground = selected
        ? dark
              ? const Color(0xFFFFEDE4)
              : const Color(0xFF592827)
        : isTarget
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final description = disks.isEmpty
        ? 'فارغ'
        : 'عدد الأقراص ${disks.length}، حجم القرص العلوي ${disks.last}';
    final diskHeight = (104 / diskCount).clamp(13.0, 22.0);
    return Semantics(
      button: true,
      selected: selected,
      label: 'برج $label، $description',
      child: Material(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(
            color: selected ? coral : colors.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 9, 5, 8),
              child: Column(
                children: [
                  SizedBox(
                    height: 128,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned(
                          top: 2,
                          bottom: 4,
                          width: 9,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFFBA8066),
                                  Color(0xFFF9CCA5),
                                  Color(0xFFAF674D),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 6,
                          left: 0,
                          right: 0,
                          child: Column(
                            spacing: 2,
                            children: [
                              for (final disk in disks.reversed)
                                FractionallySizedBox(
                                  widthFactor: 0.22 + 0.74 * disk / diskCount,
                                  child: Container(
                                    height: diskHeight,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color.lerp(
                                            _diskColors[disk - 1],
                                            Colors.white,
                                            0.22,
                                          )!,
                                          _diskColors[disk - 1],
                                        ],
                                      ),
                                      border: Border.all(
                                        color: Colors.black26,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      boxShadow: const [
                                        BoxShadow(
                                          blurRadius: 2,
                                          offset: Offset(0, 1),
                                          color: Colors.black26,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 2,
                          right: 2,
                          bottom: 0,
                          height: 7,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: isTarget
                                  ? colors.primary
                                  : isStart
                                  ? coral
                                  : const Color(0xFFA06E5C),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
