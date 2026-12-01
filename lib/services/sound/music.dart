import 'dart:math' as math;
import 'dart:typed_data';

import 'master.dart';
import 'synth.dart';

/// Sample rate of the music pad loop: half of 48 kHz, so the phone's
/// mixer only has to double it (the pad has nothing above 6 kHz).
const int padRate = 24000;
const double padSeconds = 32;

/// The pad's four chords, eight seconds each: Cadd9, Am7, Fmaj7, G6 (the
/// key of the pour notes). The music box can follow along with [padChordAt].
const List<List<double>> _chords = [
  [130.81, 196.00, 293.66, 329.63], // C3 G3 D4 E4
  [110.00, 164.81, 196.00, 261.63], // A2 E3 G3 C4
  [87.31, 174.61, 220.00, 329.63], // F2 F3 A3 E4
  [98.00, 196.00, 246.94, 329.63], // G2 G3 B3 E4
];

/// The chord the pad is on [elapsed] after it started (0..3).
int padChordAt(Duration elapsed) =>
    ((elapsed.inMilliseconds / 1000 % padSeconds) / (padSeconds / _chords.length)).floor() % _chords.length;

/// A slow, warm pad, its chords melting into each other. Voiced in the
/// octave a phone speaker can play (130 to 700 Hz, with soft overtones up
/// to about 2 kHz): the first pad sat mostly below 200 Hz, which phone
/// speakers can't reproduce, so on an iPhone it was nearly silent. The
/// lowest note of each chord stays for headphones, quietly. Every
/// frequency completes whole cycles in 32 s, so the loop is seamless.
Future<Float32List> synthPadAsync([Future<void> Function()? pause]) async {
  final n = (padRate * padSeconds).round();
  final out = Float32List(n);
  double lock(double f) => (f * padSeconds).roundToDouble() / padSeconds;
  const seg = padSeconds / 4;
  for (var c = 0; c < _chords.length; c++) {
    final center = c * seg + seg / 2;
    // Cyclic distance from the chord's center, so the last chord fades into
    // the first across the loop seam.
    final env = Float32List(n);
    for (var i = 0; i < n; i++) {
      var d = (i / padRate - center).abs();
      if (d > padSeconds / 2) d = padSeconds - d;
      env[i] = d >= seg ? 0 : 0.5 + 0.5 * math.cos(d / seg * math.pi);
    }
    for (final (k, base) in _chords[c].indexed) {
      final amp = k == 0 ? 0.3 : 1.0;
      // Two voices a breath apart (a slow chorus), each with a soft
      // second and third harmonic: warm, like a reed organ far away.
      for (final detune in const [-0.3, 0.3]) {
        await pause?.call(); // let a frame paint between voices
        final f = lock(base + detune);
        // Oscillators by rotation: much cheaper than sin() per sample.
        final osc = [
          for (final h in const [1, 2, 3])
            (math.cos(2 * math.pi * lock(f * h) / padRate), math.sin(2 * math.pi * lock(f * h) / padRate)),
        ];
        final x = [1.0, math.cos(0.3), math.cos(0.7)], y = [0.0, math.sin(0.3), math.sin(0.7)];
        const harm = [1.0, 0.5, 0.25];
        for (var i = 0; i < n; i++) {
          final e = env[i];
          if (e > 0) out[i] += amp * e * (harm[0] * y[0] + harm[1] * y[1] + harm[2] * y[2]);
          for (var h = 0; h < 3; h++) {
            final (cs, sn) = osc[h];
            final nx = x[h] * cs - y[h] * sn;
            y[h] = x[h] * sn + y[h] * cs;
            x[h] = nx;
          }
        }
      }
    }
  }
  // Rotation drifts a hair in amplitude over a million steps; the master
  // step below sets the level anyway. The high-pass runs around the loop.
  return masterTo(highPass(out, padRate, 80, loop: true), padRate, lufs: loopLufs, loop: true);
}

/// The solve, when a soundscape or music is on: a warm chord rolled upward
/// on the music's felt notes (C4 E4 G4 C5 E5), like a sigh of relief. It
/// replaced a synthesized birdsong whose 3 to 4 kHz chirps sounded shrill on
/// phone speakers.
Float32List synthSunrise() {
  final n = (sampleRate * 4.0).round();
  final out = Float32List(n);
  const notes = [261.63, 329.63, 392.00, 523.25, 659.25];
  for (var k = 0; k < notes.length; k++) {
    final note = synthFelt(notes[k]);
    final start = (k * 0.11 * sampleRate).round();
    final amp = 1.0 - k * 0.12;
    for (var i = 0; i < note.length && start + i < n; i++) {
      out[start + i] += note[i] * amp;
    }
  }
  return finishOneShot(out, sampleRate, tail: 0.3);
}

/// A soft cork "pop": a quick falling thump with a breath of air.
Float32List synthPop() {
  final r = math.Random(99);
  final n = (sampleRate * 0.16).round();
  final out = Float32List(n);
  var phase = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final f = 520 * math.exp(-t * 28) + 140;
    phase += 2 * math.pi * f / sampleRate;
    final env = (t < 0.002 ? t / 0.002 : 1) * math.exp(-t * 38);
    out[i] = env * (math.sin(phase) + 0.25 * (r.nextDouble() * 2 - 1) * math.exp(-t * 90));
  }
  return finishOneShot(out, sampleRate, highPassHz: 90, tail: 0.02);
}
