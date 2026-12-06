import 'dart:math';

import 'package:barcode_app_mywork/screens/student/games/student_games_screen.dart';
import 'package:barcode_app_mywork/screens/student/games/sudoku_game.dart';
import 'package:barcode_app_mywork/screens/student/games/sudoku_screen.dart';
import 'package:barcode_app_mywork/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder cell(int index) => find.byKey(ValueKey('sudoku-cell-$index'));
Finder digit(int value) => find.byKey(ValueKey('sudoku-digit-$value'));

void main() {
  test('each puzzle and its shuffled variants have exactly one solution', () {
    for (final difficulty in SudokuDifficulty.values) {
      for (var recipe = 0; recipe < 3; recipe++) {
        for (final seed in [11, 42]) {
          final game = SudokuGame(
            difficulty,
            random: _PickRecipe(recipe, seed),
          );
          final solutions = _solutions(game);
          expect(solutions, hasLength(1), reason: '$difficulty $recipe $seed');
          final solution = solutions.single;
          expect(game.isWon, isFalse);
          for (var index = 0; index < SudokuGame.cellCount; index++) {
            if (game.isGiven(index)) continue;
            expect(game.enter(index, solution[index]), SudokuEntry.correct);
          }
          expect(game.isWon, isTrue);
        }
      }
    }
  });

  test('notes, mistakes and undo preserve the board and fixed numbers', () {
    final game = SudokuGame(SudokuDifficulty.easy, random: Random(4));
    final answer = _solutions(game).single;
    final blanks = List.generate(
      SudokuGame.cellCount,
      (index) => index,
    ).where((index) => !game.isGiven(index)).toList();
    final index = blanks.first;
    final peer = blanks.firstWhere(
      (other) => other != index && SudokuGame.sharesUnit(index, other),
    );
    final fixed = List.generate(
      SudokuGame.cellCount,
      (index) => index,
    ).firstWhere(game.isGiven);
    final correct = answer[index];
    final wrong = correct % 9 + 1;
    game.toggleNote(index, wrong);
    game.toggleNote(peer, correct);
    expect(game.enter(index, wrong), SudokuEntry.mistake);
    expect(game.valueAt(index), 0);
    expect(game.notesAt(index), {wrong});
    expect(game.enter(fixed, wrong), SudokuEntry.unchanged);
    game.erase(fixed);
    expect(game.valueAt(fixed), answer[fixed]);

    expect(game.enter(index, correct), SudokuEntry.correct);
    expect(game.valueAt(index), correct);
    expect(game.notesAt(peer), isEmpty);
    game.erase(index);
    expect(game.valueAt(index), 0);
    expect(game.undo(), index);
    expect(game.valueAt(index), correct);
    expect(game.undo(), index);
    expect(game.valueAt(index), 0);
    expect(game.notesAt(index), {wrong});
    expect(game.notesAt(peer), {correct});
  });

  testWidgets('the Sudoku card opens a compact board with three levels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const StudentGamesScreen(),
      ),
    );
    expect(find.text('قيد الإعداد'), findsNothing);
    await tester.tap(find.text('سودوكو'));
    await tester.pumpAndSettle();
    expect(find.byType(SudokuScreen), findsOneWidget);
    expect(tester.widget<FilledButton>(digit(1)).onPressed, isNull);
    await tester.tap(find.byType(DropdownButton<SudokuDifficulty>));
    await tester.pumpAndSettle();
    expect(find.text('متوسط'), findsOneWidget);
    await tester.tap(find.text('صعب'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(RegExp(r'الخانات المتبقية (51|52|53)')),
      findsOneWidget,
    );
    expect(cell(80).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a valid solution shows the victory time after a wrong entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 870);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game = SudokuGame(SudokuDifficulty.easy, random: Random(18));
    final answer = _solutions(game).single;
    final blanks = List.generate(
      SudokuGame.cellCount,
      (index) => index,
    ).where((index) => !game.isGiven(index)).toList();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SudokuScreen(random: Random(18)),
      ),
    );
    final first = blanks.first;
    final wrong = answer[first] % 9 + 1;
    await tester.tap(cell(first));
    await tester.pump();
    await tester.tap(find.text('ملاحظات'));
    await tester.pump();
    await tester.tap(digit(wrong));
    await tester.pump();
    expect(
      find.descendant(of: cell(first), matching: find.text('$wrong')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('تراجع'));
    await tester.pump();
    await tester.tap(find.text('ملاحظات'));
    await tester.pump();
    final keypadPosition = tester.getCenter(digit(wrong));
    await tester.tap(digit(wrong));
    await tester.pump();
    expect(find.text('روح ركز بالمحاضرة أحسنلك'), findsOneWidget);
    expect(tester.getCenter(digit(wrong)), keypadPosition);
    expect(
      find.descendant(of: cell(first), matching: find.text('$wrong')),
      findsNothing,
    );

    for (final index in blanks) {
      await tester.tap(cell(index));
      await tester.pump();
      await tester.tap(digit(answer[index]));
      await tester.pump();
    }
    expect(find.text('الخانات المتبقية 0'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'مبروك!! خسرت \u2066\d{2,}:\d{2}\u2069 من وقتك'),
      ),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(digit(1)).onPressed, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _PickRecipe implements Random {
  _PickRecipe(this.recipe, int seed) : _random = Random(seed);

  final int recipe;
  final Random _random;
  bool _pickedRecipe = false;

  @override
  int nextInt(int max) {
    if (_pickedRecipe) return _random.nextInt(max);
    _pickedRecipe = true;
    return recipe;
  }

  @override
  bool nextBool() => _random.nextBool();

  @override
  double nextDouble() => _random.nextDouble();
}

List<List<int>> _solutions(SudokuGame game) {
  final board = List.generate(SudokuGame.cellCount, game.valueAt);
  final matches = <List<int>>[];

  List<int> candidates(int index) {
    final used = <int>{};
    final row = index ~/ 9;
    final column = index % 9;
    for (var offset = 0; offset < 9; offset++) {
      used.add(board[row * 9 + offset]);
      used.add(board[offset * 9 + column]);
      used.add(
        board[(row ~/ 3 * 3 + offset ~/ 3) * 9 + column ~/ 3 * 3 + offset % 3],
      );
    }
    return [
      for (var digit = 1; digit <= 9; digit++)
        if (!used.contains(digit)) digit,
    ];
  }

  void search() {
    var cell = -1;
    var choices = const <int>[];
    for (var index = 0; index < board.length; index++) {
      if (board[index] != 0) continue;
      final options = candidates(index);
      if (options.isEmpty) return;
      if (cell < 0 || options.length < choices.length) {
        cell = index;
        choices = options;
      }
    }
    if (cell < 0) {
      matches.add(List.of(board));
      return;
    }
    for (final digit in choices) {
      board[cell] = digit;
      search();
      if (matches.length == 2) break;
    }
    board[cell] = 0;
  }

  search();
  return matches;
}
