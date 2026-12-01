import 'dart:math' as math;
import 'dart:typed_data';

import 'master.dart';

/// The iPhone's own output rate (and most Androids' and browsers'): sounds
/// made at 48 kHz play bit for bit, with no resampling on the way out.
const int sampleRate = 48000;

/// Two octaves of C-major pentatonic: anything you play sounds pleasant.
/// It starts on G4, a fourth lower than it used to (C5 to A6): the top
/// note drops from 1760 to 1319 Hz. Pitch is one of the strongest cues of
/// how urgent a sound feels (Edworthy, Loxley & Dennis 1991), and
/// register is one of the main cues listeners use to hear emotion in
/// music (Eerola, Friberg & Bresin 2013). Every note stays well above the ~200 Hz a phone speaker plays.
const List<double> scale = [
  392.00, 440.00, 523.25, 587.33, 659.25, // G4 A4 C5 D5 E5
  783.99, 880.00, 1046.50, 1174.66, 1318.51, // G5 A5 C6 D6 E6
];

/// No partial of any sound is made above this (it used to be 9 kHz).
/// Psychoacoustic sharpness, which rises with high-frequency energy
/// (Zwicker & Fastl, Psychoacoustics; measured per DIN 45692), is a
/// main driver of how unpleasant a sound is judged.
const double brightLimit = 6000;

/// A soft onset: a quarter sine over [seconds]. Mainly an engineering
/// choice: a 1 to 3 ms onset clicks and splashes energy across the
/// spectrum, raising sharpness. (Envelope shape had only a small effect
/// on urgency in Edworthy et al. 1991.) Onsets of 6 to 12 ms still sound plucked and
/// immediate.
double softAttack(double t, double seconds) => t < seconds ? math.sin(t / seconds * math.pi / 2) : 1.0;

/// How much to lift the octave overtone of a low note, 0..1: full at G4,
/// none from C5 up. A phone speaker hardly plays below ~400 Hz, so the
/// lowest pour notes would otherwise sound thin there; the brighter
/// overtone carries their pitch instead.
double lowNoteLift(double freq) => ((520 - freq) / 130).clamp(0.0, 1.0);

/// A soft kalimba-like pluck, synthesized so the app ships no audio files.
Float32List pluck(double freq, {double seconds = 0.9}) {
  final n = (sampleRate * seconds).round();
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final attack = softAttack(t, 0.009);
    final body = math.sin(2 * math.pi * freq * t) * math.exp(-t * 5.0);
    final bell = math.sin(2 * math.pi * freq * 2.0 * t) * 0.22 * (1 + lowNoteLift(freq)) * math.exp(-t * 11);
    // The metal tine, quieter than it was, and left out where it would ring
    // above [brightLimit].
    final tine = freq * 5.4 > brightLimit ? 0.0 : math.sin(2 * math.pi * freq * 5.4 * t) * 0.05 * math.exp(-t * 28);
    out[i] = 0.42 * attack * (body + bell + tine);
  }
  return finishOneShot(out, sampleRate);
}

/// 16-bit mono WAV file bytes (for the native audio player).
Uint8List toWav(Float32List samples, {int rate = sampleRate}) {
  final data = ByteData(44 + samples.length * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  // TPDF dither (the mastering standard): fading tails turn into a faint,
  // smooth hiss far below hearing instead of gritty rounding distortion.
  final r = math.Random(1);
  for (var i = 0; i < samples.length; i++) {
    final v = samples[i] * 32767 + r.nextDouble() - r.nextDouble();
    data.setInt16(44 + i * 2, v.round().clamp(-32768, 32767), Endian.little);
  }
  return data.buffer.asUint8List();
}

/// A short glass "clink" for when marbles land: inharmonic partials that die
/// out fast, like tapping a glass tube near its thick base. It was the
/// sharpest sound in the game (2.2 to 3 kHz fundamentals, 2 ms attack, heard
/// on nearly every move); now it rings at C6 to E6 (1.0 to 1.3 kHz), 6 ms
/// attack and much softer upper partials (the 2.76x partial, which is
/// out of key, is down to 0.12).
Float32List synthClink(double freq) {
  final n = (sampleRate * 0.35).round();
  final out = Float32List(n);
  const partials = [1.0, 2.76, 5.40, 8.93];
  const amps = [1.0, 0.12, 0.1, 0.05];
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    var v = 0.0;
    for (var p = 0; p < partials.length; p++) {
      // Partials above 9 kHz sounded like a screech (and some went past what
      // the sample rate can hold, folding back as noise).
      // (A partial just under the limit still splashes past it while the
      // attack lasts, so the clink keeps a kilohertz of room.)
      if (freq * partials[p] > brightLimit - 1000) continue;
      v += amps[p] * math.sin(2 * math.pi * freq * partials[p] * t) * math.exp(-t * (14 + p * 9));
    }
    out[i] = 0.22 * v * softAttack(t, 0.006);
  }
  return finishOneShot(out, sampleRate, tail: 0.03);
}

/// The music's own instrument: a soft felt music box an octave below the
/// pours, with a slow, rounded attack, so the soundtrack never sounds like a
/// ball landing.
Float32List synthFelt(double freq) {
  final n = (sampleRate * 2.4).round();
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final attack = t < 0.035 ? math.sin(t / 0.035 * math.pi / 2) : 1.0;
    final body = math.sin(2 * math.pi * freq * t) * math.exp(-t * 1.6);
    final warm = math.sin(2 * math.pi * freq * 2 * t + 0.6) * 0.22 * math.exp(-t * 3.2);
    final air = math.sin(2 * math.pi * freq * 3 * t) * 0.06 * math.exp(-t * 6);
    out[i] = 0.5 * attack * (body + warm + air);
  }
  return finishOneShot(out, sampleRate, tail: 0.15);
}

/// "Not there": a soft, low double bump, like knocking on a felt-covered
/// box. Clearly different from every note (so it never reads as a wrong
/// note), and too gentle to feel like a telling-off.
Float32List synthBump() {
  final n = (sampleRate * 0.26).round();
  final out = Float32List(n);
  for (final (k, (at, f, amp)) in const [(0.0, 294.0, 1.0), (0.1, 247.0, 0.5)].indexed) {
    final start = (at * sampleRate).round();
    var phase = 0.0;
    for (var i = start; i < n; i++) {
      final t = (i - start) / sampleRate;
      // The pitch sags a little as the knock dies, like a soft drum.
      phase += 2 * math.pi * f * (1 + 0.25 * math.exp(-t * 60)) / sampleRate;
      final env = softAttack(t, 0.007) * math.exp(-t * 32);
      out[i] += amp * env * (math.sin(phase) + 0.25 * math.sin(2 * phase + k));
    }
  }
  return finishOneShot(out, sampleRate, highPassHz: 120, tail: 0.03);
}
