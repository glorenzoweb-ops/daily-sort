import 'package:daily_sort/game/board.dart';
import 'package:daily_sort/game/daily.dart';
import 'package:daily_sort/game/game_controller.dart';
import 'package:daily_sort/services/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Three colors, one empty tube. Pouring the first tube's two 2s into the
/// empty tube leaves no pour anywhere.
DailyPuzzle _trap() => DailyPuzzle(
  number: 0,
  day: dayOf(DateTime(2026, 12, 1)),
  spec: weekdaySpecs[DateTime.monday]!,
  start: BoardState([
    [1, 2, 2],
    [1, 1, 0],
    [2, 0, 0],
    [],
  ], 3),
  solution: const [],
  moveLimit: 99,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a board with no pour left says it is stuck, and undo clears it', () async {
    SharedPreferences.setMockInitialValues({});
    final g = GameController(_trap(), await Storage.open(), tutorial: true);
    expect(g.stuck, isFalse);
    g.tap(0);
    g.tap(3);
    expect(g.stuck, isTrue);
    expect(g.status, GameStatus.playing);
    g.undo();
    expect(g.stuck, isFalse);
  });

  test('restore puts back the moves and the attempt count a restart cleared', () async {
    SharedPreferences.setMockInitialValues({});
    final g = GameController(puzzleForDay(dayForNumber(3)), await Storage.open());
    final m = g.board.legalMoves().first;
    g.tap(m.from);
    g.tap(m.to);
    final moves = List.of(g.history), attempts = g.attempts;
    g.restart();
    expect(g.history, isEmpty);
    expect(g.attempts, attempts + 1);
    g.restore(moves, attempts);
    expect(g.history, moves);
    expect(g.attempts, attempts);
    expect(g.board.canonicalKey, g.puzzle.start.apply(m).canonicalKey);
  });
}
