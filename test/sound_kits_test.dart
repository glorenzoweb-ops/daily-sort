import 'dart:math' as math;
import 'dart:typed_data';

import 'package:daily_sort/services/clip.dart';
import 'package:daily_sort/services/sound/kits.dart';
import 'package:daily_sort/services/sound/master.dart';
import 'package:daily_sort/services/sound/synth.dart';
import 'package:flutter_test/flutter_test.dart';

double _peak(Float32List s) => s.fold(0.0, (m, v) => math.max(m, v.abs()));
double _rms(Float32List s) => math.sqrt(s.fold(0.0, (a, v) => a + v * v) / s.length);

void main() {
  test('every theme maps to its own sound kit', () {
    expect(SoundKit.byTheme('pastel'), SoundKit.pastel);
    expect(SoundKit.byTheme('neon'), SoundKit.neon);
    expect(SoundKit.byTheme('nope'), SoundKit.candy);
  });

  test('every kit sounds clean, never clips, and stays about as loud as Candy', () {
    final candyNote = _rms(SoundKit.candy.note(scale[4]));
    final candyLand = _rms(SoundKit.candy.land(SoundKit.candy.landFreqs[1]));
    for (final kit in SoundKit.values) {
      for (final f in [scale.first, scale[4], scale.last]) {
        final s = kit.note(f);
        expect(s.every((v) => v.isFinite), isTrue, reason: kit.name);
        expect(_peak(s), lessThan(0.9), reason: '${kit.name} note');
        // Starts and ends quietly: no clicks.
        expect(s.first.abs(), lessThan(0.05), reason: kit.name);
        expect(s.last.abs(), lessThan(0.01), reason: kit.name);
      }
      final r = _rms(kit.note(scale[4])) / candyNote;
      expect(r, inInclusiveRange(0.4, 2.5), reason: '${kit.name} note loudness $r');
      for (final f in kit.landFreqs) {
        final s = kit.land(f);
        expect(_peak(s), lessThan(0.9), reason: '${kit.name} landing');
        expect(s.last.abs(), lessThan(0.01), reason: kit.name);
      }
      final l = _rms(kit.land(kit.landFreqs[1])) / candyLand;
      expect(l, inInclusiveRange(0.3, 3), reason: '${kit.name} landing loudness $l');
    }
  });

  test('the roll gets longer with more marbles and stays soft', () {
    for (var m = 1; m <= 5; m++) {
      final s = synthRoll(m);
      expect(_peak(s), lessThanOrEqualTo(peakCeiling), reason: '$m marbles');
      expect(_rms(s), greaterThan(0.005), reason: '$m marbles');
      if (m > 1) expect(s.length, greaterThan(synthRoll(m - 1).length));
    }
  });

  test('the solve song uses the theme instrument', () {
    final candy = SolveClip.songPcm([0, 3, 5]);
    final harp = SolveClip.songPcm([0, 3, 5], kit: SoundKit.jewel);
    expect(harp.length, candy.length);
    expect(harp, isNot(equals(candy)));
  });
}
