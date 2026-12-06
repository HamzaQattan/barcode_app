import 'package:barcode_app_mywork/screens/student/games/hanoi_game.dart';
import 'package:barcode_app_mywork/screens/student/games/hanoi_screen.dart';
import 'package:barcode_app_mywork/screens/student/games/student_games_screen.dart';
import 'package:barcode_app_mywork/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder peg(int index) => find.byKey(ValueKey('hanoi-peg-$index'));

void main() {
  test('each disk count can be solved in its minimum number of moves', () {
    for (var count = HanoiGame.minDisks; count <= HanoiGame.maxDisks; count++) {
      final game = HanoiGame(count);
      void transfer(int disks, int from, int to, int spare) {
        if (disks == 0) return;
        transfer(disks - 1, from, spare, to);
        expect(game.move(from, to), isTrue);
        transfer(disks - 1, spare, to, from);
      }

      expect(game.isWon, isFalse);
      transfer(count, 0, 2, 1);
      expect(game.isWon, isTrue);
      expect(game.moves, game.minimumMoves);
      expect(game.move(2, 0), isFalse);
    }
    expect(HanoiGame(3).minimumMoves, 7);
    expect(HanoiGame(8).minimumMoves, 255);
  });

  test('invalid moves leave the pegs and move count unchanged', () {
    final game = HanoiGame(3);
    expect(game.move(2, 0), isFalse);
    expect(game.move(0, 0), isFalse);
    expect(game.move(0, 2), isTrue);
    expect(game.move(0, 2), isFalse);
    expect(game.disksOn(0), [3, 2]);
    expect(game.disksOn(1), isEmpty);
    expect(game.disksOn(2), [1]);
    expect(game.moves, 1);
  });

  testWidgets('Hanoi opens from the card and can win after an invalid move', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const StudentGamesScreen(),
      ),
    );
    await tester.tap(find.text('برج هانوي'));
    await tester.pumpAndSettle();
    expect(find.byType(HanoiScreen), findsOneWidget);

    Future<void> move(int from, int to) async {
      await tester.tap(peg(from));
      await tester.pump();
      await tester.tap(peg(to));
      await tester.pump();
    }

    await move(0, 2);
    await move(0, 2);
    expect(find.text('روح ركز بالمحاضرة أحسنلك'), findsOneWidget);
    expect(find.text('الحركات 1'), findsOneWidget);
    await tester.tap(peg(1));
    await tester.pump();
    expect(find.text('روح ركز بالمحاضرة أحسنلك'), findsNothing);
    for (final (from, to) in [(2, 1), (0, 2), (1, 0), (1, 2), (0, 2)]) {
      await move(from, to);
    }
    expect(find.text('الحركات 7'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'مبروك!! خسرت \u2066\d{2,}:\d{2}\u2069 من وقتك'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the disk selector reaches eight and restart can be cancelled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const HanoiScreen()),
    );
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8').last);
    await tester.pumpAndSettle();
    expect(find.text('الأقل 255'), findsOneWidget);

    await tester.tap(peg(0));
    await tester.pump();
    await tester.tap(peg(1));
    await tester.pump();
    expect(find.text('الحركات 1'), findsOneWidget);
    await tester.tap(find.byTooltip('جولة جديدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('الحركات 1'), findsOneWidget);

    await tester.tap(find.byTooltip('جولة جديدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ من جديد'));
    await tester.pumpAndSettle();
    expect(find.text('الحركات 0'), findsOneWidget);
    expect(find.text('الأقل 255'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
