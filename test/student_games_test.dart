import 'dart:math';

import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/student/games/minesweeper_game.dart';
import 'package:barcode_app_mywork/screens/student/games/minesweeper_screen.dart';
import 'package:barcode_app_mywork/screens/student/games/puzzle_support.dart';
import 'package:barcode_app_mywork/screens/student/student_home_screen.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_attendance_store.dart';

Finder cell(int index) => find.byKey(ValueKey('mine-cell-$index'));

void main() {
  test('victory time shows minutes before seconds with leading zeroes', () {
    expect(
      puzzleVictoryMessage(1845),
      'مبروك!! خسرت \u206630:45\u2069 من وقتك',
    );
    expect(puzzleVictoryMessage(65), 'مبروك!! خسرت \u206601:05\u2069 من وقتك');
  });

  test('the first reveal and its neighbors are safe at every difficulty', () {
    for (final difficulty in MineDifficulty.values) {
      final game = MinesweeperGame(difficulty, random: Random(3));
      final side = difficulty.side;
      final first = side + 1;
      game.reveal(first);
      final cells = List.generate(difficulty.cellCount, (index) => index);
      expect(cells.where(game.isMine), hasLength(difficulty.mineCount));
      expect(game.isOpen(first), isTrue);
      expect(game.neighboringMines(first), 0);
      for (final index in cells.where(game.isOpen)) {
        expect(game.isMine(index), isFalse);
        final neighbors = cells.where(
          (other) =>
              other != index &&
              (other ~/ side - index ~/ side).abs() <= 1 &&
              (other % side - index % side).abs() <= 1 &&
              game.isMine(other),
        );
        expect(game.neighboringMines(index), neighbors.length);
      }
    }
  });

  test('flags protect a square and are limited to the number of mines', () {
    final game = MinesweeperGame(MineDifficulty.easy, random: Random(7));
    for (var index = 0; index <= game.difficulty.mineCount; index++) {
      game.toggleFlag(index);
    }
    expect(game.remainingFlags, 0);
    expect(game.isFlagged(game.difficulty.mineCount), isFalse);
    game.reveal(0);
    expect(game.status, MineGameStatus.ready);
    game.toggleFlag(0);
    expect(game.remainingFlags, 1);
    game.reveal(0);
    expect(game.isOpen(0), isTrue);
  });

  testWidgets('the student reaches two-column games and opens Minesweeper', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = User(id: 'games-student', role: UserRole.student);
    final api = MockAttendanceApi();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentHomeScreen(
          user: user,
          onSignOut: () async {},
          onOpenProfile: () {},
          createAttendanceSync: (user) => AttendanceSync(
            student: user,
            api: api,
            store: MemoryAttendanceStore(),
            hasNetwork: () async => false,
            networkChanges: const Stream.empty(),
            readLocation: () async => null,
          ),
          loadAttendanceSummary: () async => [],
        ),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ألعاب'));
    await tester.pumpAndSettle();
    final mines = find.text('كاسحة الألغام');
    final hanoi = find.text('برج هانوي');
    final sudoku = find.text('سودوكو');
    expect(tester.getTopLeft(mines).dy, tester.getTopLeft(hanoi).dy);
    expect(
      tester.getTopLeft(sudoku).dy,
      greaterThan(tester.getTopLeft(mines).dy),
    );
    final covers = find.byType(Image);
    expect(covers, findsNWidgets(3));
    for (var index = 0; index < 3; index++) {
      final size = tester.getSize(covers.at(index));
      expect(size.width, greaterThanOrEqualTo(130));
      expect(size.aspectRatio, closeTo(4 / 3, 0.01));
    }
    await tester.tap(mines);
    await tester.pumpAndSettle();
    expect(cell(0), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a mine shows the requested loss message and allows restarting', (
    tester,
  ) async {
    const seed = 41;
    final sample = MinesweeperGame(MineDifficulty.easy, random: Random(seed))
      ..reveal(0);
    final mine = List.generate(
      sample.difficulty.cellCount,
      (i) => i,
    ).firstWhere(sample.isMine);
    await tester.pumpWidget(
      MaterialApp(home: MinesweeperScreen(random: Random(seed))),
    );
    await tester.tap(cell(0));
    await tester.pump();
    await tester.tap(cell(mine));
    await tester.pump();
    expect(find.text('روح ركز بالمحاضرة أحسنلك'), findsOneWidget);
    await tester.tap(find.byTooltip('العب مجدداً'));
    await tester.pump();
    expect(find.text('روح ركز بالمحاضرة أحسنلك'), findsNothing);
    expect(find.text('الأعلام المتبقية 5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening every safe cell displays the victory time', (
    tester,
  ) async {
    const seed = 41;
    final sample = MinesweeperGame(MineDifficulty.easy, random: Random(seed))
      ..reveal(0);
    await tester.pumpWidget(
      MaterialApp(home: MinesweeperScreen(random: Random(seed))),
    );
    await tester.tap(cell(0));
    await tester.pump();
    for (var index = 1; index < sample.difficulty.cellCount; index++) {
      if (sample.isMine(index) || sample.isOpen(index)) continue;
      sample.reveal(index);
      await tester.ensureVisible(cell(index));
      await tester.pump();
      await tester.tap(cell(index));
      await tester.pump();
    }
    expect(
      find.textContaining(
        RegExp(r'مبروك!! خسرت \u2066\d{2,}:\d{2}\u2069 من وقتك'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
