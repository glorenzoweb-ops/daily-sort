import 'package:daily_sort/game/board.dart';
import 'package:daily_sort/game/daily.dart';
import 'package:daily_sort/services/friends.dart';
import 'package:daily_sort/ui/duel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a result link carries the solve and reads it back', () {
    final p = puzzleForDay(dayForNumber(5));
    final r = FriendResult(name: 'Ana', number: 5, moves: p.solution.length, path: p.solution);
    final back = FriendResult.decode(r.encode())!;
    expect(back.name, 'Ana');
    expect(back.path, p.solution);
    expect(FriendResult.fromJson(back.toJson()).path, p.solution);
  });

  test('old links without moves still work, and broken moves are dropped', () {
    expect(FriendResult.decode('5-12-1-3-Ana')!.path, isEmpty);
    expect(FriendResult.decode('5-12-1-3-Ana~zz')!.path, isEmpty); // wrong length
    expect(FriendResult.decode('5-1-1-3-Ana~0')!.path, isEmpty); // odd length
    expect(cleanName('A~na'), 'Ana');
  });

  test('a replay stops at a move that does not fit', () {
    final p = puzzleForDay(dayForNumber(5));
    final good = replayBoards(p.start, p.solution);
    expect(good.length, p.solution.length + 1);
    expect(good.last.isSolved, isTrue);
    final bad = replayBoards(p.start, [p.solution.first, const Move(30, 1), ...p.solution.skip(1)]);
    expect(bad.length, 2);
  });

  testWidgets('the duel sheet plays both solves and names the winner', (tester) async {
    final p = puzzleForDay(dayForNumber(5));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DuelSheet(puzzle: p, myName: 'Me', friendName: 'Ana', myPath: p.solution, friendPath: p.solution),
          ),
        ),
      ),
    );
    await tester.pump(Duration(milliseconds: 600 * (p.solution.length + 2)));
    expect(find.textContaining('A tie!'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
  });
}
