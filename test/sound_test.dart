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
      // Little above 6 kHz: the sharpest part of the spectrum.
      var hi = Float32List.fromList(s);
      for (var k = 0; k < 4; k++) {
        hi = highPass(hi, ambienceRate, 6000);
      }
      final top = 10 * math.log(hi.fold(0.0, (a, v) => a + v * v) / s.fold(0.0, (a, v) => a + v * v)) / math.ln10;
      expect(top, lessThan(-20), reason: '${a.name} has ${top.toStringAsFixed(1)} dB above 6 kHz');
      final accent = synthAccent(a);
      if (accent != null) {
        expect(peakOf(accent), lessThanOrEqualTo(peakCeiling));
        expect(accent.first, 0);
        expect(accent.last, 0);
      }
    }
  });

  test('clink is short and mastered', () {
    final c = synthClink(1240);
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

  test('the pad chord changes once a breath (10 s) and wraps around', () {
    expect(padChordAt(Duration.zero), 0);
    expect(padChordAt(const Duration(seconds: 11)), 1);
    expect(padChordAt(const Duration(seconds: 39)), 3);
    expect(padChordAt(const Duration(seconds: 41)), 0);
  });

  test('the music breathes 6 times a minute, 4 s in and 6 s out, at 72 BPM', () {
    expect(60 / beatSeconds, closeTo(72, 1e-9));
    expect(breathSeconds / beatSeconds, closeTo(12, 1e-9));
    expect(padSeconds % breathSeconds, 0);
    expect(breathAt(0), closeTo(0, 1e-9));
    expect(breathAt(4), closeTo(1, 1e-9));
    expect(breathAt(10), closeTo(0, 1e-9));
    // Rising for 4 s, falling for 6.
    expect(breathAt(2), greaterThan(breathAt(1)));
    expect(breathAt(7), lessThan(breathAt(5)));
    expect(breathAt(7), closeTo(0.5, 1e-9));
  });

  test('every effect starts softly and stays out of the sharp top octaves', () {
    final sounds = <String, Float32List>{
      'pop': synthPop(),
      'bump': synthBump(),
      for (final k in SoundKit.values) ...{
        for (final (i, f) in scale.indexed) '${k.name} note $i': k.note(f),
        for (final f in k.landFreqs) '${k.name} land $f': k.land(f),
      },
      for (final a in Ambience.values) 'accent ${a.name}': ?synthAccent(a),
    };
    for (final MapEntry(key: name, value: s) in sounds.entries) {
      // Rise time: how long the 1 ms envelope takes from 10% to 90% of its
      // peak. Under ~2 ms a sound clicks and reads as an alert.
      final env = [
        for (var i = 0; i + 48 <= s.length; i += 12)
          math.sqrt(s.sublist(i, i + 48).fold(0.0, (a, v) => a + v * v) / 48),
      ];
      final top = env.reduce(math.max);
      final rise = (env.indexWhere((e) => e >= 0.9 * top) - env.indexWhere((e) => e >= 0.1 * top)) * 12 / sampleRate;
      expect(rise, greaterThan(0.0025), reason: '$name attack ${(rise * 1000).toStringAsFixed(1)} ms');
      // Energy above 6 kHz (a steep 8th-order high-pass), relative to the
      // whole sound.
      var hi = Float32List.fromList(s);
      for (var k = 0; k < 4; k++) {
        hi = highPass(hi, sampleRate, 6000);
      }
      final ratio = 10 * math.log(hi.fold(0.0, (a, v) => a + v * v) / s.fold(0.0, (a, v) => a + v * v)) / math.ln10;
      expect(ratio, lessThan(-30), reason: '$name has ${ratio.toStringAsFixed(1)} dB above 6 kHz');
      // ...and none of it hides below 200 Hz, where a phone speaker is
      // silent.
      var low = Float32List.fromList(s);
      for (var k = 0; k < 4; k++) {
        low = lowPass(low, sampleRate, 200);
      }
      final lowRatio = 10 * math.log(low.fold(0.0, (a, v) => a + v * v) / s.fold(0.0, (a, v) => a + v * v)) / math.ln10;
      expect(lowRatio, lessThan(-15), reason: '$name has ${lowRatio.toStringAsFixed(1)} dB below 200 Hz');
    }
  });

  test('landings are tuned to notes of the key (C pentatonic)', () {
    const pitchClasses = [0, 2, 4, 7, 9]; // C D E G A
    for (final k in SoundKit.values) {
      for (final f in k.landFreqs) {
        final semis = 12 * math.log(f / 261.63) / math.ln2;
        final nearest = semis.round();
        expect((semis - nearest).abs() * 100, lessThan(20), reason: '${k.name} $f is between notes');
        expect(pitchClasses, contains(nearest % 12), reason: '${k.name} $f is out of key');
      }
    }
  });

  test('the lowest pour notes still come through a phone speaker', () {
    for (final k in SoundKit.values.where((k) => k != SoundKit.jewel)) {
      for (final f in scale.take(3)) {
        final s = k.note(f);
        // A sealed micro speaker rolls off like a 2nd-order high-pass,
        // here at 400 Hz.
        final phone = highPass(Float32List.fromList(s), sampleRate, 400);
        final loss = momentaryMaxLufs(s, sampleRate) - momentaryMaxLufs(phone, sampleRate);
        expect(loss, lessThan(3), reason: '${k.name} $f loses ${loss.toStringAsFixed(1)} dB');
      }
    }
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
