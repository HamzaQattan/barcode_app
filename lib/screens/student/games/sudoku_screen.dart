import 'dart:math';

import 'package:flutter/material.dart';

import '../../../widgets/app_chrome.dart';
import 'puzzle_style.dart';
import 'puzzle_support.dart';
import 'sudoku_game.dart';

class SudokuScreen extends StatefulWidget {
  const SudokuScreen({super.key, this.random});

  final Random? random;

  @override
  State<SudokuScreen> createState() => _SudokuScreenState();
}

class _SudokuScreenState extends State<SudokuScreen> {
  final _clock = PuzzleClock();
  late SudokuGame _game;
  int? _selectedCell;
  bool _notesMode = false;
  bool _madeMistake = false;

  @override
  void initState() {
    super.initState();
    _game = SudokuGame(SudokuDifficulty.easy, random: widget.random);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _selectCell(int index) => setState(() {
    _selectedCell = index;
    _madeMistake = false;
  });

  void _enterDigit(int digit) {
    final index = _selectedCell;
    if (index == null || _game.isGiven(index) || _game.isWon) return;
    _clock.start();
    setState(() {
      if (_notesMode) {
        _game.toggleNote(index, digit);
        _madeMistake = false;
      } else {
        _madeMistake = _game.enter(index, digit) == SudokuEntry.mistake;
        if (_game.isWon) _clock.finish();
      }
    });
  }

  Future<void> _newPuzzle(SudokuDifficulty difficulty) async {
    if (_game.canUndo) {
      final confirmed = await confirmPuzzleRestart(context);
      if (!mounted || !confirmed) return;
    }
    _clock.reset();
    setState(() {
      _game = SudokuGame(difficulty, random: widget.random);
      _selectedCell = null;
      _notesMode = false;
      _madeMistake = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const style = PuzzleStyle.sudoku;
    final won = _game.isWon;
    final selected = _selectedCell;
    final canEdit = selected != null && !_game.isGiven(selected) && !won;
    final canEnter = canEdit && (!_notesMode || _game.valueAt(selected) == 0);

    return Scaffold(
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            tooltip: 'طريقة اللعب',
            icon: const Icon(Icons.help_outline),
            onPressed: () => showPuzzleRules(
              context,
              'املأ الخانات بالأرقام من ١ إلى ٩ بحيث لا يتكرر رقم في الصف أو '
              'العمود أو المربع ٣ × ٣. اختر خانة ثم رقماً. '
              'فعّل «ملاحظات» لكتابة الأرقام المحتملة داخل الخانة.',
            ),
          ),
          IconButton(
            tooltip: 'لغز جديد',
            icon: const Icon(Icons.restart_alt),
            onPressed: () => _newPuzzle(_game.difficulty),
          ),
        ],
      ),
      body: PuzzleStage(
        style: style,
        title: 'سودوكو',
        celebrate: won,
        maxWidth: 450,
        children: [
          PuzzleBanner(
            style: style,
            label: 'الصعوبة',
            selector: DropdownButton<SudokuDifficulty>(
              isExpanded: true,
              value: _game.difficulty,
              items: [
                for (final level in SudokuDifficulty.values)
                  DropdownMenuItem(
                    value: level,
                    child: Text(level.label),
                  ),
              ],
              onChanged: (level) {
                if (level != null && level != _game.difficulty) {
                  _newPuzzle(level);
                }
              },
            ),
          ),
          const SizedBox(height: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: _madeMistake
                  ? colors.errorContainer
                  : style.panel(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 8,
                horizontal: 12,
              ),
              // The keypad stays in place when feedback replaces the stats.
              child: Stack(
                alignment: AlignmentDirectional.centerStart,
                fit: StackFit.passthrough,
                children: [
                  Visibility(
                    visible: _madeMistake,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        puzzleMistakeMessage,
                        style: TextStyle(color: colors.onErrorContainer),
                      ),
                    ),
                  ),
                  Visibility(
                    visible: !_madeMistake,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: style.ink(context)),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        runSpacing: 4,
                        spacing: 12,
                        children: [
                          PuzzleStat(
                            icon: Icons.grid_on,
                            text: 'الخانات المتبقية ${_game.emptyCells}',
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: _SudokuBoard(
              game: _game,
              selected: selected,
              invalidEntry: _madeMistake,
              onSelect: _selectCell,
            ),
          ),
          const SizedBox(height: 8),
          if (won) ...[
            PuzzleNotice(
              message: puzzleVictoryMessage(_clock.seconds),
              won: true,
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: const Text('ملاحظات'),
                avatar: const Icon(Icons.edit_outlined),
                selectedColor: style.panel(context),
                selected: _notesMode,
                onSelected: won
                    ? null
                    : (value) => setState(() {
                        _notesMode = value;
                        _madeMistake = false;
                      }),
              ),
              IconButton(
                tooltip: 'امسح الخانة',
                icon: const Icon(Icons.backspace_outlined),
                onPressed: canEdit
                    ? () => setState(() {
                        _game.erase(selected);
                        _madeMistake = false;
                      })
                    : null,
              ),
              IconButton(
                tooltip: 'تراجع',
                icon: const Icon(Icons.undo),
                onPressed: _game.canUndo
                    ? () => setState(() {
                        _selectedCell = _game.undo();
                        _madeMistake = false;
                      })
                    : null,
              ),
              if (selected == null)
                Text(
                  'اختر خانة ثم رقماً.',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _SudokuKeypad(onDigit: canEnter ? _enterDigit : null),
        ],
      ),
    );
  }
}

class _SudokuBoard extends StatelessWidget {
  const _SudokuBoard({
    required this.game,
    required this.selected,
    required this.invalidEntry,
    required this.onSelect,
  });

  final SudokuGame game;
  final int? selected;
  final bool invalidEntry;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final ink = PuzzleStyle.sudoku.ink(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: ink, width: 2)),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              children: [
                for (var row = 0; row < SudokuGame.side; row++)
                  Expanded(
                    child: Row(
                      children: [
                        for (var col = 0; col < SudokuGame.side; col++)
                          Expanded(
                            child: _cell(context, row, col),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, int row, int column) {
    final colors = Theme.of(context).colorScheme;
    final ink = PuzzleStyle.sudoku.ink(context);
    final panel = PuzzleStyle.sudoku.panel(context);
    final dark = colors.brightness == Brightness.dark;
    final index = row * SudokuGame.side + column;
    final value = game.valueAt(index);
    final given = game.isGiven(index);
    final isSelected = selected == index;
    final related = selected != null && SudokuGame.sharesUnit(selected!, index);
    final matching =
        selected != null && value != 0 && value == game.valueAt(selected!);
    final notes = game.notesAt(index);
    final alternatingBlock =
        (row ~/ SudokuGame.boxSide + column ~/ SudokuGame.boxSide).isOdd;
    final surface = switch ((isSelected, matching, related)) {
      (true, _, _) when invalidEntry => colors.errorContainer,
      (true, _, _) => dark ? const Color(0xFF764159) : const Color(0xFFFFC5D6),
      (_, true, _) => colors.primaryContainer,
      (_, _, true) => panel,
      _ =>
        alternatingBlock
            ? Color.lerp(colors.surface, panel, 0.40)!
            : colors.surfaceContainerLowest,
    };
    final foreground = isSelected
        ? (invalidEntry
              ? colors.onErrorContainer
              : dark
              ? const Color(0xFFFFE6F3)
              : const Color(0xFF581D40))
        : matching
        ? colors.onPrimaryContainer
        : given
        ? colors.onSurface
        : ink;
    final description = switch (value) {
      0 when notes.isEmpty => 'فارغة',
      0 => 'ملاحظات ${(notes.toList()..sort()).join('، ')}',
      _ when given => '$value، رقم ثابت',
      _ => '$value',
    };

    BorderSide dividingLine(int coordinate) {
      final next = coordinate + 1;
      if (next == SudokuGame.side) return BorderSide.none;
      if (next % SudokuGame.boxSide == 0) {
        return BorderSide(color: ink, width: 1.5);
      }
      return BorderSide(color: colors.outlineVariant, width: 0.6);
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'الصف ${row + 1}، العمود ${column + 1}، $description',
      child: Material(
        color: surface,
        child: InkWell(
          key: ValueKey('sudoku-cell-$index'),
          onTap: () => onSelect(index),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: isSelected
                  ? Border.all(
                      color: invalidEntry ? colors.error : ink,
                      width: 2,
                    )
                  : Border(
                      right: dividingLine(column),
                      bottom: dividingLine(row),
                    ),
            ),
            child: ExcludeSemantics(
              child: value == 0
                  ? _SudokuNotes(notes: notes)
                  : Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$value',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: given
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SudokuNotes extends StatelessWidget {
  const _SudokuNotes({required this.notes});

  final Set<int> notes;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.expand();
    return Column(
      children: [
        for (var row = 0; row < SudokuGame.boxSide; row++)
          Expanded(
            child: Row(
              children: [
                for (var col = 0; col < SudokuGame.boxSide; col++)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          notes.contains(row * SudokuGame.boxSide + col + 1)
                              ? '${row * SudokuGame.boxSide + col + 1}'
                              : '',
                          style: const TextStyle(fontSize: 9, height: 1),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SudokuKeypad extends StatelessWidget {
  const _SudokuKeypad({required this.onDigit});

  final ValueChanged<int>? onDigit;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      spacing: 5,
      children: [
        _keys(context, 1, 5),
        _keys(context, 6, SudokuGame.side),
      ],
    ),
  );

  Widget _keys(BuildContext context, int first, int last) => Row(
    spacing: 6,
    children: [
      for (var digit = first; digit <= last; digit++)
        Expanded(
          child: FilledButton.tonal(
            key: ValueKey('sudoku-digit-$digit'),
            onPressed: onDigit == null ? null : () => onDigit!(digit),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: EdgeInsets.zero,
              backgroundColor: PuzzleStyle.sudoku.ink(context),
              foregroundColor: PuzzleStyle.sudoku.panel(context),
              disabledBackgroundColor: PuzzleStyle.sudoku.panel(context),
              disabledForegroundColor: PuzzleStyle.sudoku
                  .ink(context)
                  .withValues(alpha: 0.72),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              '$digit',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
        ),
    ],
  );
}
