import '../game/daily.dart';
import '../game/game_controller.dart';
import '../game/puzzle_cache.dart';
import 'friends.dart';
import 'puzzles.dart';
import 'storage.dart';

/// One player's week in the friends league.
class LeagueRow {
  final String name;
  final bool isMe;

  /// Stars per day, Monday first: null for a day still to come, 0 for one
  /// not solved (or not shared).
  final List<int?> days;
  final int moves;
  const LeagueRow(this.name, this.isMe, this.days, this.moves);

  int get stars => days.fold(0, (a, b) => a + (b ?? 0));
  int get solved => days.where((d) => (d ?? 0) > 0).length;
}

/// The weekly friends league: stars from each daily, Monday to Sunday.
/// Everyone starts at zero on Monday, and nobody is ever moved down. Friends
/// count from the results they shared with you.
class League {
  final Storage storage;
  final Friends friends;
  final Puzzles? puzzles;
  League(this.storage, this.friends, [this.puzzles]);

  static const maxStars = 21;

  /// The puzzle number of the Monday of [number]'s week.
  static int mondayOf(int number) => number - (dayForNumber(number).weekday - 1);

  /// A daily's par: saved with your own solve, remembered, or worked out
  /// again in the background.
  Future<int?> parFor(int number) async {
    final known = storage.day(number)?.par ?? storage.par(number);
    if (known != null) return known;
    final cached = storage.cachedPuzzle(number);
    if (cached != null) {
      final day = dayForNumber(number);
      final p = decodePuzzle(cached, number: number, day: day, spec: specFor(day));
      if (p != null) {
        await storage.setPar(number, p.par);
        return p.par;
      }
    }
    final ps = puzzles;
    if (ps == null) return null;
    try {
      final p = await ps.archive(number);
      await storage.setPar(number, p.par);
      return p.par;
    } catch (_) {
      return null;
    }
  }

  /// The week that holds [today], ranked: most stars, then fewest moves.
  /// [group] limits it to that group (you're always in).
  Future<List<LeagueRow>> week(int today, {int? weekOf, Group? group}) async {
    final monday = mondayOf(weekOf ?? today);
    final days = [for (var i = 0; i < 7; i++) monday + i];
    final pars = <int, int?>{
      for (final d in days)
        if (d >= 1 && d <= today) d: await parFor(d),
    };

    final rows = <LeagueRow>[];
    // You.
    var myMoves = 0;
    final mine = <int?>[];
    for (final d in days) {
      if (d > today) {
        mine.add(null);
        continue;
      }
      final r = d >= 1 ? storage.day(d) : null;
      final par = pars[d];
      if (r != null && r.solved && r.solvedMoves != null && par != null) {
        mine.add(GameController.starsFor(r.solvedMoves!, par));
        myMoves += r.solvedMoves!;
      } else {
        mine.add(0);
      }
    }
    rows.add(LeagueRow(storage.myName, true, mine, myMoves));

    // Friends, from what they sent.
    final byName = <String, Map<int, FriendResult>>{};
    final shown = <String, String>{};
    for (final r in friends.all) {
      if (!days.contains(r.number) || r.number > today) continue;
      if (group != null && !group.has(r.name)) continue;
      final k = r.name.toLowerCase();
      shown[k] = r.name;
      (byName[k] ??= {})[r.number] = r;
    }
    for (final e in byName.entries) {
      var moves = 0;
      final stars = <int?>[];
      for (final d in days) {
        if (d > today) {
          stars.add(null);
          continue;
        }
        final r = e.value[d];
        final par = pars[d];
        if (r != null && par != null) {
          stars.add(GameController.starsFor(r.moves, par));
          moves += r.moves;
        } else {
          stars.add(0);
        }
      }
      rows.add(LeagueRow(shown[e.key]!, false, stars, moves));
    }
    rows.sort((a, b) {
      final s = b.stars.compareTo(a.stars);
      if (s != 0) return s;
      final m = a.moves.compareTo(b.moves);
      if (m != 0) return m;
      return (a.isMe ? 0 : 1).compareTo(b.isMe ? 0 : 1);
    });
    return rows;
  }

  /// Last week's winner (name, stars), when at least two people played.
  Future<(LeagueRow, int)?> lastWinner(int today, {Group? group}) async {
    final lastSunday = mondayOf(today) - 1;
    if (lastSunday < 1) return null;
    final rows = await week(lastSunday, group: group);
    final played = rows.where((r) => r.stars > 0).toList();
    if (played.length < 2) return null;
    return (played.first, played.first.stars);
  }
}
