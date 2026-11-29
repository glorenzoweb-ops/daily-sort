import 'dart:typed_data';

import 'package:daily_sort/game/daily.dart';
import 'package:daily_sort/game/game_controller.dart';
import 'package:daily_sort/services/clip.dart';
import 'package:daily_sort/services/sound/synth.dart';
import 'package:daily_sort/services/storage.dart';
import 'package:daily_sort/ui/share_cards.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the solve song lasts as long as the video and is not silent', () {
    final pcm = SolveClip.songPcm([0, 3, 5, 9]);
    const seconds = SolveClip.intro + SolveClip.perMove * 4 + SolveClip.outro;
    expect(pcm.length, (seconds * sampleRate).ceil() * 2);
    final peak = pcm.buffer.asByteData().getInt16(((SolveClip.intro + 0.01) * sampleRate).round() * 2, Endian.little);
    expect(peak, isNot(0));
  });

  test('pour notes stay on the scale', () {
    expect(SolveClip.noteIndex(0, 0), 0);
    expect(SolveClip.noteIndex(30, 5), scale.length - 1);
  });

  testWidgets('a clip frame is raw RGBA at the video size, mid-solve and finished', (tester) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final s = await Storage.open();
      final p = puzzleForDay(DateTime(2026, 11, 26));
      final g = GameController(p, s);
      for (final m in p.solution) {
        g.tap(m.from);
        g.tap(m.to);
      }
      final d = ShareCardData(
        number: p.number,
        dayLabel: 'Thu, Nov 26',
        moves: g.movesUsed,
        par: p.par,
        stars: g.stars,
        streak: 3,
        pours: g.pours,
        tubeCount: p.start.tubeCount,
        solved: [for (final t in g.board.tubes) List.of(t)],
      );
      const size = Size(360, 640);
      final mid = await renderClipFrame(
        d,
        atMove: 2,
        tubes: [for (final t in p.start.apply(p.solution[0]).apply(p.solution[1]).tubes) List.of(t)],
        size: size,
      );
      final end = await renderClipFrame(d, tubes: d.solved, size: size);
      expect(mid.length, 360 * 640 * 4);
      expect(end.length, 360 * 640 * 4);
      expect(mid, isNot(equals(end)));
    });
  });
}
