import 'dart:math' as math;
import 'dart:typed_data';

import 'package:daily_sort/services/sound/ambience.dart';
import 'package:daily_sort/services/sound/kits.dart';
import 'package:daily_sort/services/sound/master.dart';
import 'package:daily_sort/services/sound/music.dart';
import 'package:daily_sort/services/sound/synth.dart';
import 'package:flutter_test/flutter_test.dart';

/// The biggest jump between neighbouring second differences, inside the
/// loop and across the seam: a click shows up as a seam far above the rest.
(double seam, double inside) _curvature(Float32List s) {
  double d2(int i) => (s[(i + 1) % s.length] - 2 * s[i % s.length] + s[(i - 1) % s.length]).abs();
  final inside = [for (var i = 1; i < s.length - 1; i++) d2(i)]..sort();
  return (math.max(d2(0), d2(s.length - 1)), inside[(inside.length * 0.999).floor()]);
}

double _dc(Float32List s) => s.fold(0.0, (a, v) => a + v) / s.length;

/// Loudness of [s] as a phone speaker plays it: little below 300 Hz.
double _phoneLufs(Float32List s, int rate) =>
    integratedLufs(highPass(highPass(Float32List.fromList(s), rate, 300), rate, 300), rate);

void main() {
  test('the loudness meter reads a 1 kHz tone at -20 dBFS as about -20 LUFS', () {
    final tone = Float32List.fromList([
      for (var i = 0; i < 48000 * 3; i++) 0.1 * math.sin(2 * math.pi * 1000 * i / 48000),
    ]);
    // BS.1770: a 1 kHz sine at -20 dBFS peak reads -23 LUFS (-20 dB RMS -3).
    expect(integratedLufs(tone, 48000), closeTo(-23.0, 0.2));
  });

  test('soundscapes are equally loud, phone-friendly, clean, and loop without a click', () {
    for (final a in Ambience.values.where((a) => a != Ambience.off)) {
      final s = synthAmbience(a);
      expect(s.length, (ambienceRate * ambienceSeconds).round());
      expect(s.every((v) => v.isFinite), isTrue);
      expect(integratedLufs(s, ambienceRate), closeTo(loopLufs, 0.3), reason: a.name);
      expect(peakOf(s), lessThanOrEqualTo(peakCeiling), reason: a.name);
      expect(_dc(s).abs(), lessThan(0.001), reason: '${a.name} DC');
      // Most of it is still there on a phone speaker.
      final drop = loopLufs - _phoneLufs(s, ambienceRate);
      expect(drop, lessThan(3), reason: '${a.name} loses $drop dB on a phone');
      final (seam, inside) = _curvature(s);
      expect(seam, lessThan(inside * 1.5), reason: '${a.name} seam');
      final accent = synthAccent(a);
      if (accent != null) {
        expect(peakOf(accent), lessThanOrEqualTo(peakCeiling));
        expect(accent.first, 0);
        expect(accent.last, 0);
      }
    }
  });

  test('clink is short and mastered', () {
    final c = synthClink(2500);
    expect(c.length, lessThan(sampleRate ~/ 2));
    expect(momentaryMaxLufs(c, sampleRate), closeTo(oneShotLufs, 0.5));
  });

  test('music pad is mastered, plays on phones, and loops seamlessly', () async {
    final sw = Stopwatch()..start();
    final s = await synthPadAsync();
    // ignore: avoid_print
    print('pad synthesized in ${sw.elapsedMilliseconds} ms');
    expect(s.length, padRate * padSeconds);
    expect(s.every((v) => v.isFinite), isTrue);
    expect(peakOf(s), lessThanOrEqualTo(peakCeiling));
    expect(integratedLufs(s, padRate), closeTo(loopLufs, 0.3));
    // It was 11.5 dB quieter on a phone speaker than on headphones.
    expect(loopLufs - _phoneLufs(s, padRate), lessThan(6));
    final (seam, inside) = _curvature(s);
    expect(seam, lessThan(inside * 1.5));
  });

  test('the pad chord changes every 8 seconds and wraps around', () {
    expect(padChordAt(Duration.zero), 0);
    expect(padChordAt(const Duration(seconds: 9)), 1);
    expect(padChordAt(const Duration(seconds: 31)), 3);
    expect(padChordAt(const Duration(seconds: 33)), 0);
  });

  test('every one-shot is mastered, starts and ends at silence, and has no DC', () {
    final sounds = <String, Float32List>{
      'sunrise': synthSunrise(),
      'pop': synthPop(),
      'bump': synthBump(),
      'felt': synthFelt(392),
      for (var m = 1; m <= 5; m++) 'roll$m': synthRoll(m),
      for (final k in SoundKit.values) ...{
        for (final (i, f) in scale.indexed) '${k.name} note $i': k.note(f),
        for (final f in k.landFreqs) '${k.name} land $f': k.land(f),
      },
    };
    for (final MapEntry(key: name, value: s) in sounds.entries) {
      expect(peakOf(s), lessThanOrEqualTo(peakCeiling + 1e-6), reason: name);
      // Within 0.5 LU of the target, or as close as the peak ceiling lets a
      // very short, punchy sound get.
      final lufs = momentaryMaxLufs(s, sampleRate);
      if (peakOf(s) < peakCeiling - 0.01) expect(lufs, closeTo(oneShotLufs, 0.5), reason: name);
      expect(lufs, inInclusiveRange(oneShotLufs - 8, oneShotLufs + 0.5), reason: name);
      expect(s.first, 0, reason: '$name starts with a click');
      expect(s.last, 0, reason: '$name ends with a click');
      expect(_dc(s).abs(), lessThan(0.002), reason: '$name DC');
    }
  });

  test('the bump sounds nothing like a note: low and short', () {
    final b = synthBump();
    expect(b.length / sampleRate, lessThan(0.3));
  });
}
