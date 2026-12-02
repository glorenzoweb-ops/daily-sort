import 'dart:math' as math;

import '../game/daily.dart';
import '../game/puzzle_cache.dart';
import 'background.dart';
import 'log.dart';
import 'storage.dart';

/// Hands out puzzles without making the player wait: daily puzzles are saved
/// once generated, tomorrow's is prepared while you look at today's result,
/// and the next Unwind puzzle is always ready before you ask for it.
class Puzzles {
  final Storage storage;
  Puzzles(this.storage);

  final _rnd = math.Random();
  Future<DailyPuzzle>? _nextUnwind;

  Future<DailyPuzzle> daily(DateTime now) async {
    final day = dayOf(now);
    final n = puzzleNumberFor(day);
    final raw = storage.cachedPuzzle(n);
    if (raw != null) {
      final p = decodePuzzle(raw, number: n, day: day, spec: specFor(day));
      if (p != null) return p;
    }
    final p = await runInBackground(puzzleForDay, day);
    await storage.cachePuzzle(n, encodePuzzle(p));
    return p;
  }

  /// A past daily puzzle for the archive (not cached: it's a one-off).
  Future<DailyPuzzle> archive(int number) => runInBackground(puzzleForDay, dayForNumber(number));

  /// Quietly prepares the next [days] daily puzzles, one at a time (call it
  /// at a calm moment). They open instantly, even offline.
  Future<void> prefetchAhead(DateTime now, {int days = 7}) async {
    final today = puzzleNumberFor(dayOf(now));
    for (var k = 1; k <= days; k++) {
      final day = dayOf(now).add(Duration(days: k));
      final n = puzzleNumberFor(day);
      if (storage.cachedPuzzle(n) != null) continue;
      try {
        final p = await runInBackground(puzzleForDay, day);
        await storage.cachePuzzle(n, encodePuzzle(p), today: today);
      } catch (e) {
        logQuietly('puzzles', e);
      }
    }
  }

  /// The level Unwind puzzles are made at (saved).
  UnwindLevel get level => UnwindLevel.values.asNameMap()[storage.unwindLevel] ?? UnwindLevel.medium;

  /// The next Unwind puzzle: already prepared if [prefetchUnwind] ran at
  /// the same level.
  Future<DailyPuzzle> unwind() {
    final l = level;
    final next = _nextLevel == l ? _nextUnwind : null;
    _nextUnwind = null;
    return next ?? _makeUnwind(l);
  }

  void prefetchUnwind() {
    if (_nextUnwind != null && _nextLevel == level) return;
    _nextLevel = level;
    _nextUnwind = _makeUnwind(level);
  }

  UnwindLevel? _nextLevel;

  Future<DailyPuzzle> _makeUnwind(UnwindLevel level) {
    final seed = _rnd.nextInt(0x7FFFFFFF);
    return runInBackground(_practice, (seed, level));
  }

  static DailyPuzzle _practice((int, UnwindLevel) a) => practicePuzzle(a.$1, level: a.$2);
}
