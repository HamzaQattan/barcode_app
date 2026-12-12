import 'dart:math';

import 'package:flutter/material.dart';

import '../../../widgets/app_chrome.dart';
import 'minesweeper_game.dart';
import 'puzzle_style.dart';
import 'puzzle_support.dart';

enum _Move { reveal, flag }

class MinesweeperScreen extends StatefulWidget {
  const MinesweeperScreen({super.key, this.random});

  final Random? random;

  @override
  State<MinesweeperScreen> createState() => _MinesweeperScreenState();
}

class _MinesweeperScreenState extends State<MinesweeperScreen> {
  late MinesweeperGame _game;
  var _move = _Move.reveal;
  final _clock = PuzzleClock();

  @override
  void initState() {
    super.initState();
    _game = MinesweeperGame(MineDifficulty.easy, random: widget.random);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _reveal(int index) {
    if (_game.isFlagged(index)) return;
    if (_game.status == MineGameStatus.ready) _clock.start();
    setState(() {
      _game.reveal(index);
      if (_game.isFinished) _clock.finish();
    });
  }

  void _flag(int index) => setState(() => _game.toggleFlag(index));

  Future<void> _newRound(MineDifficulty difficulty) async {
    if (_game.status == MineGameStatus.playing) {
      final confirmed = await confirmPuzzleRestart(context);
      if (!mounted || !confirmed) return;
    }
    _clock.reset();
    setState(() {
      _game = MinesweeperGame(difficulty, random: widget.random);
      _move = _Move.reveal;
    });
  }

  void _showRules() => showPuzzleRules(
    context,
    'اكشف كل الخانات الآمنة. الرقم يُبيّن عدد الألغام حول الخانة. '
    'اضغط مطوّلاً أو اختر وضع «علم» لتعليم الخانة المشبوهة. '
    'عند وضع عدد الأعلام المطابق لرقم خانة مكشوفة، اضغط الرقم لكشف بقية جيرانها.',
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const style = PuzzleStyle.mines;
    return Scaffold(
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            tooltip: 'طريقة اللعب',
            icon: const Icon(Icons.help_outline),
            onPressed: _showRules,
          ),
          IconButton(
            tooltip: 'جولة جديدة',
            icon: const Icon(Icons.restart_alt),
            onPressed: () => _newRound(_game.difficulty),
          ),
        ],
      ),
      body: PuzzleStage(
        style: style,
        title: 'كاسحة الألغام',
        celebrate: _game.status == MineGameStatus.won,
        children: [
          PuzzleBanner(
            style: style,
            label: 'الصعوبة',
            selector: DropdownButton<MineDifficulty>(
              isExpanded: true,
              value: _game.difficulty,
              items: [
                for (final level in MineDifficulty.values)
                  DropdownMenuItem(
                    value: level,
                    child: Text('${level.label} · ${level.side}×${level.side}'),
                  ),
              ],
              onChanged: (level) {
                if (level != null && level != _game.difficulty) {
                  _newRound(level);
                }
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: style.ink(context)),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 4,
                children: [
                  PuzzleStat(
                    icon: Icons.flag_outlined,
                    text: 'الأعلام المتبقية ${_game.remainingFlags}',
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
          SegmentedButton<_Move>(
            segments: const [
              ButtonSegment(
                value: _Move.reveal,
                label: Text('كشف'),
                icon: Icon(Icons.visibility_outlined),
              ),
              ButtonSegment(
                value: _Move.flag,
                label: Text('علم'),
                icon: Icon(Icons.flag_outlined),
              ),
            ],
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.selected) &&
                        !states.contains(WidgetState.disabled)
                    ? style.panel(context)
                    : colors.surface,
              ),
            ),
            selected: {_move},
            showSelectedIcon: false,
            onSelectionChanged: _game.isFinished
                ? null
                : (selection) => setState(() => _move = selection.single),
          ),
          const SizedBox(height: 10),
          if (_game.isFinished) ...[
            _result(colors),
            const SizedBox(height: 10),
          ],
          DecoratedBox(
            decoration: BoxDecoration(
              color: style.panel(context),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: style.ink(context).withValues(alpha: 0.30),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                itemCount: _game.difficulty.cellCount,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: _game.difficulty.side,
                  crossAxisSpacing: 3,
                  mainAxisSpacing: 3,
                ),
                itemBuilder: (_, index) => _cell(index, colors),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _result(ColorScheme colors) {
    final won = _game.status == MineGameStatus.won;
    return Semantics(
      liveRegion: true,
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        tileColor: won ? colors.primaryContainer : colors.errorContainer,
        iconColor: won ? colors.onPrimaryContainer : colors.onErrorContainer,
        textColor: won ? colors.onPrimaryContainer : colors.onErrorContainer,
        leading: Icon(
          won ? Icons.emoji_events_outlined : Icons.warning_amber_rounded,
        ),
        title: Text(
          won ? puzzleVictoryMessage(_clock.seconds) : puzzleMistakeMessage,
        ),
        trailing: IconButton(
          tooltip: 'العب مجدداً',
          onPressed: () => _newRound(_game.difficulty),
          icon: const Icon(Icons.replay),
        ),
      ),
    );
  }

  Widget _cell(int index, ColorScheme colors) {
    final opened = _game.isOpen(index);
    final flagged = _game.isFlagged(index);
    final visibleMine = _game.isFinished && _game.isMine(index);
    final detonated = _game.detonated == index;
    final wrongFlag = _game.isFinished && flagged && !visibleMine;
    final count = _game.neighboringMines(index);
    final border = BorderRadius.circular(6);
    final dark = colors.brightness == Brightness.dark;
    final gold = dark ? const Color(0xFFFFDB93) : const Color(0xFF684415);
    final covered = !opened && !flagged && !visibleMine;
    final face = switch ((detonated, wrongFlag, visibleMine, flagged, opened)) {
      (true, _, _, _, _) => colors.error,
      (_, true, _, _, _) || (_, _, true, _, _) => colors.errorContainer,
      (_, _, _, true, _) =>
        dark ? const Color(0xFF6D502B) : const Color(0xFFFFDEA1),
      (_, _, _, _, true) =>
        dark ? const Color(0xFF102E2E) : const Color(0xFFF2FBF6),
      _ => const Color(0xFF82DCC6),
    };
    final foreground = detonated ? colors.onError : colors.onErrorContainer;
    final state = switch ((visibleMine, wrongFlag, flagged, opened)) {
      (true, _, _, _) => 'لغم',
      (_, true, _, _) => 'علم في مكان خاطئ',
      (_, _, true, _) => 'عليها علم',
      (_, _, _, true) when count > 0 => '$count ألغام مجاورة',
      (_, _, _, true) => 'خالية',
      _ => 'مغلقة',
    };
    final side = _game.difficulty.side;
    return Semantics(
      button: true,
      label: 'الصف ${index ~/ side + 1}، العمود ${index % side + 1}، $state',
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: border,
        color: face,
        child: Ink(
          decoration: BoxDecoration(
            gradient: covered
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFB4EFE0), Color(0xFF64BEAA)],
                  )
                : null,
            border: covered
                ? const Border(
                    bottom: BorderSide(color: Color(0xFF348B79), width: 2),
                  )
                : null,
          ),
          child: InkWell(
            key: ValueKey('mine-cell-$index'),
            borderRadius: border,
            onTap: _game.isFinished
                ? null
                : _move == _Move.flag
                ? () => _flag(index)
                : () => _reveal(index),
            onLongPress: _game.isFinished ? null : () => _flag(index),
            child: ExcludeSemantics(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: visibleMine
                      ? Icon(
                          _game.status == MineGameStatus.won
                              ? Icons.flag
                              : Icons.adjust,
                          size: 17,
                          color: foreground,
                        )
                      : flagged
                      ? Icon(
                          wrongFlag ? Icons.close : Icons.flag_rounded,
                          size: 17,
                          color: wrongFlag ? foreground : gold,
                        )
                      : opened && count > 0
                      ? Text(
                          '$count',
                          style: TextStyle(
                            color: count.isOdd
                                ? dark
                                      ? const Color(0xFFB4EFE0)
                                      : const Color(0xFF125A50)
                                : dark
                                ? const Color(0xFFFFC4B2)
                                : const Color(0xFF943E38),
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
