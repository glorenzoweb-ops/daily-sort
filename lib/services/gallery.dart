import '../game/board.dart';
import '../game/game_controller.dart';
import 'puzzles.dart';
import 'storage.dart';

/// One daily's painting: what the solve drew.
class Painting {
  final int number;
  final int tubeCount;
  final List<PourInfo> pours;
  const Painting(this.number, this.tubeCount, this.pours);
}

/// A painting as short text: the tube count, then six base-36 characters per
/// pour (from, to, color, balls, landing height, tube completed).
String encodeArt(int tubeCount, List<PourInfo> pours) {
  String d(int v) => v.clamp(0, 35).toRadixString(36);
  final b = StringBuffer('$tubeCount:');
  for (final p in pours) {
    b
      ..write(d(p.move.from))
      ..write(d(p.move.to))
      ..write(d(p.color))
      ..write(d(p.count))
      ..write(d(p.destSlot))
      ..write(p.completedTube ? '1' : '0');
  }
  return b.toString();
}

/// Null if [raw] isn't a painting.
({int tubeCount, List<PourInfo> pours})? decodeArt(String? raw) {
  if (raw == null) return null;
  final colon = raw.indexOf(':');
  if (colon < 1) return null;
  final tubes = int.tryParse(raw.substring(0, colon));
  final body = raw.substring(colon + 1);
  if (tubes == null || tubes < 2 || tubes > 36 || body.length % 6 != 0) return null;
  final pours = <PourInfo>[];
  for (var i = 0; i < body.length; i += 6) {
    final v = [for (var k = 0; k < 5; k++) int.tryParse(body[i + k], radix: 36)];
    if (v.any((x) => x == null)) return null;
    pours.add(PourInfo(Move(v[0]!, v[1]!), v[2]!, v[3]!, v[4]!, body[i + 5] == '1'));
  }
  return (tubeCount: tubes, pours: pours);
}

/// Every daily you've solved, as a painting. Solves from before the gallery
/// existed are painted again from their saved moves (the puzzle is rebuilt
/// in the background) and kept.
class Gallery {
  final Storage storage;
  final Puzzles puzzles;
  Gallery(this.storage, this.puzzles);

  bool solved(int number) => storage.day(number)?.solved ?? false;

  /// The painting if it's already saved.
  Painting? saved(int number) {
    final a = decodeArt(storage.art(number));
    return a == null ? null : Painting(number, a.tubeCount, a.pours);
  }

  /// The painting, rebuilding it if needed. Null for an unsolved day.
  Future<Painting?> load(int number) async {
    final have = saved(number);
    if (have != null) return have;
    final r = storage.day(number);
    if (r == null || !r.solved || r.moves.isEmpty) return null;
    final p = await puzzles.archive(number);
    final pours = poursFor(p.start, r.moves);
    if (pours.isEmpty) return null;
    await storage.setArt(number, encodeArt(p.start.tubeCount, pours));
    return Painting(number, p.start.tubeCount, pours);
  }

  /// How many dailies you've painted (solved) so far, up to [today].
  int count(int today) => [for (var n = 1; n <= today; n++) n].where(solved).length;
}
