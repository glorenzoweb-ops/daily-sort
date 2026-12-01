import 'dart:math' as math;
import 'dart:typed_data';

import 'master.dart';
import 'synth.dart';

/// Background soundscapes, synthesized (no audio files). Each is a seamless
/// loop of [ambienceSeconds] at [ambienceRate], plus "accents" (a log
/// popping, a big drip, a near cricket) that [Sounds] drops in at random
/// times and places, so the soundscape never audibly repeats.
enum Ambience { off, rain, waves, fireplace, night }

/// Half of 48 kHz: the phone's mixer only has to double it, and nothing in
/// a soundscape needs more than 10 kHz.
const int ambienceRate = 24000;
const double ambienceSeconds = 20;

String ambienceLabel(Ambience a) => switch (a) {
  Ambience.off => 'Off',
  Ambience.rain => 'Rain',
  Ambience.waves => 'Waves',
  Ambience.fireplace => 'Fireplace',
  Ambience.night => 'Night',
};

/// The soundscape loop, mastered to [loopLufs]. Every layer sits where a
/// phone speaker can play it: the first versions of Waves and Fireplace
/// were mostly rumble below 200 Hz, so on an iPhone they were nearly
/// silent, and normalized by raw level they ranged 11 dB apart.
Float32List synthAmbience(Ambience a) {
  final rnd = math.Random(a.index * 7919 + 17);
  final n = (ambienceRate * ambienceSeconds).round();
  const fade = ambienceRate; // a 1 s crossfade from the tail into the head
  final raw = Float32List(n + fade);
  switch (a) {
    case Ambience.off:
      return Float32List(n);
    case Ambience.rain:
      _rain(raw, rnd);
    case Ambience.waves:
      _waves(raw, rnd, n);
    case Ambience.fireplace:
      _fire(raw, rnd, n);
    case Ambience.night:
      _night(raw, rnd);
  }
  highPass(raw, ambienceRate, 50);
  final out = Float32List(n)..setRange(0, n, raw);
  // Equal-power crossfade: the tail and head are unrelated noise, and a
  // straight-line fade would dip 3 dB in the middle, once per loop.
  for (var i = 0; i < fade; i++) {
    final w = i / fade * math.pi / 2;
    out[i] = raw[i] * math.sin(w) + raw[n + i] * math.cos(w);
  }
  return masterTo(out, ambienceRate, lufs: loopLufs, loop: true);
}

/// The accent one-shot for [a] (at [sampleRate]), or null for none.
Float32List? synthAccent(Ambience a) => switch (a) {
  Ambience.rain => _drip(),
  Ambience.fireplace => _logPop(),
  Ambience.night => _cricket(),
  Ambience.waves || Ambience.off => null,
};

/// Seconds between accents, at least and at most.
(double, double) accentGap(Ambience a) => switch (a) {
  Ambience.rain => (1.5, 5.0),
  Ambience.fireplace => (1.2, 6.0),
  Ambience.night => (3.0, 9.0),
  _ => (5.0, 10.0),
};

double _white(math.Random r) => r.nextDouble() * 2 - 1;

/// White noise through a band [lo]..[hi] Hz.
Float32List _band(int n, math.Random r, double lo, double hi) {
  final o = Float32List(n);
  for (var i = 0; i < n; i++) {
    o[i] = _white(r);
  }
  return lowPass(highPass(o, ambienceRate, lo), ambienceRate, hi);
}

void _mix(Float32List into, Float32List layer, double gain, [double Function(int i)? env]) {
  for (var i = 0; i < into.length; i++) {
    into[i] += gain * layer[i] * (env == null ? 1 : env(i));
  }
}

/// A smooth 0..1 swell: quick to rise, slow to fall, and exactly 0 at both
/// ends so a wave never starts with a jump.
double _swell(double p) {
  if (p < 0.28) return math.pow(math.sin(math.pi / 2 * p / 0.28), 2).toDouble();
  const end = 0.0608; // e^-2.8
  return (math.exp(-(p - 0.28) * 3.9) - end) / (1 - end);
}

void _rain(Float32List o, math.Random r) {
  final n = o.length;
  _mix(o, _band(n, r, 900, 7000), 0.35); // the hiss of rain on leaves
  _mix(o, _band(n, r, 180, 900), 0.55); // the body of it, on the roof
  // Patter: lots of tiny, soft drops, none loud enough to stand out (a
  // loud one would be heard coming round again every loop).
  final patter = Float32List(n);
  final drops = (n / ambienceRate * 90).round();
  for (var d = 0; d < drops; d++) {
    final at = r.nextInt(n - 200);
    final amp = 0.15 + 0.35 * math.pow(r.nextDouble(), 2);
    final len = 40 + r.nextInt(120);
    for (var k = 0; k < len; k++) {
      patter[at + k] += amp * _white(r) * math.exp(-k / (len / 5));
    }
  }
  _mix(o, lowPass(highPass(patter, ambienceRate, 1500), ambienceRate, 6000), 0.5);
}

void _waves(Float32List o, math.Random r, int loop) {
  final n = o.length;
  final wash = _band(n, r, 250, 2600), fizz = _band(n, r, 2500, 8000), deep = _band(n, r, 70, 400);
  // Two waves per loop, of different sizes and lengths (9 s and 11 s), so
  // the sea doesn't breathe like a metronome.
  const waves = [(0.0, 9.0, 1.0), (9.0, 11.0, 0.75)];
  double env(int i, double lag) {
    final t = (i / ambienceRate - lag) % ambienceSeconds;
    for (final (start, len, size) in waves) {
      if (t >= start && t < start + len) return size * _swell((t - start) / len);
    }
    return 0;
  }

  _mix(o, wash, 0.9, (i) => 0.12 + env(i, 0));
  _mix(o, fizz, 0.22, (i) => env(i, 0.6)); // foam hissing after the crash
  _mix(o, deep, 0.8, (i) => 0.35 + 0.65 * env(i, 0.3));
}

void _fire(Float32List o, math.Random r, int loop) {
  final n = o.length;
  // The roar of the flames, breathing slowly (periods that divide the loop).
  double flicker(int i) {
    final t = i / ambienceRate;
    return 1 +
        0.2 * math.sin(2 * math.pi * t * 7 / ambienceSeconds) +
        0.12 * math.sin(2 * math.pi * t * 17 / ambienceSeconds + 1);
  }

  _mix(o, _band(n, r, 120, 650), 1.0, flicker);
  _mix(o, _band(n, r, 900, 3500), 0.12, flicker);
  // Crackles: mostly tiny, a few bigger, never one big enough to remember.
  final crackle = Float32List(n);
  final count = (n / ambienceRate * 16).round();
  for (var c = 0; c < count; c++) {
    final at = r.nextInt(n - 200);
    final amp = 0.2 + 0.8 * math.pow(r.nextDouble(), 3);
    final len = 20 + r.nextInt(110);
    for (var k = 0; k < len; k++) {
      crackle[at + k] += amp * _white(r) * math.exp(-k / (len / 4));
    }
  }
  _mix(o, lowPass(highPass(crackle, ambienceRate, 1200), ambienceRate, 7000), 0.6);
}

void _night(Float32List o, math.Random r) {
  final n = o.length;
  _mix(o, _band(n, r, 150, 900), 0.5); // still, warm air
  // Two crickets, one near, one far, each with its own steady rhythm (real
  // crickets keep time; it's what makes them restful).
  for (final (f, gap, amp) in const [(4400.0, 0.82, 0.05), (4050.0, 1.13, 0.025)]) {
    var t0 = r.nextDouble() * gap;
    while (t0 < ambienceSeconds + 1) {
      for (var c = 0; c < 3; c++) {
        final start = ((t0 + c * 0.055) * ambienceRate).round();
        final len = (0.03 * ambienceRate).round();
        for (var k = 0; k < len && start + k < n; k++) {
          final env = math.pow(math.sin(math.pi * k / len), 2);
          o[start + k] += amp * env * math.sin(2 * math.pi * f * k / ambienceRate);
        }
      }
      t0 += gap * (0.95 + r.nextDouble() * 0.1);
    }
  }
}

/// A big raindrop off the gutter: a water "plink" whose pitch rises, as a
/// bubble's does (sine pings that hold one pitch sound electronic).
Float32List _drip() {
  final n = (sampleRate * 0.12).round();
  final out = Float32List(n);
  var phase = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    phase += 2 * math.pi * 1100 * (1 + 0.6 * (1 - math.exp(-t * 40))) / sampleRate;
    out[i] = math.min(1.0, t / 0.001) * math.exp(-t * 45) * math.sin(phase);
  }
  return finishOneShot(out, sampleRate, highPassHz: 300, tail: 0.02);
}

/// A log settling in the fire: a sharp little snap with a short hiss.
Float32List _logPop() {
  final r = math.Random(5);
  final n = (sampleRate * 0.09).round();
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    out[i] = _white(r) * (math.exp(-t * 300) + 0.15 * math.exp(-t * 40));
  }
  return finishOneShot(lowPass(out, sampleRate, 6000), sampleRate, highPassHz: 700, tail: 0.02);
}

/// One near cricket chirp (three quick pulses).
Float32List _cricket() {
  final n = (sampleRate * 0.2).round();
  final out = Float32List(n);
  final len = (0.03 * sampleRate).round();
  for (var c = 0; c < 3; c++) {
    final start = (c * 0.055 * sampleRate).round();
    for (var k = 0; k < len; k++) {
      final env = math.pow(math.sin(math.pi * k / len), 2);
      out[start + k] += env * math.sin(2 * math.pi * 4250 * k / sampleRate);
    }
  }
  return finishOneShot(out, sampleRate, highPassHz: 1000, tail: 0.01);
}
