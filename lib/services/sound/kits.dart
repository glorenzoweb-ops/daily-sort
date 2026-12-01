import 'dart:math' as math;
import 'dart:typed_data';

import 'master.dart';
import 'synth.dart';

/// Each marble theme has its own instrument for the pour notes (and so for
/// the solve song) and its own landing sound. Everything stays below 9 kHz
/// and soft at the start: bright, sharp sounds turned shrill on phone
/// speakers.
enum SoundKit {
  /// Kalimba notes and a glass clink: the original sound.
  candy('Kalimba'),

  /// Music box notes and a soft wooden "tok".
  pastel('Music box'),

  /// Harp notes and a warm, low crystal chime.
  jewel('Harp'),

  /// A warm synth with a little echo, and a round blip.
  neon('Warm synth');

  final String instrument;
  const SoundKit(this.instrument);

  static SoundKit byTheme(String themeId) => SoundKit.values.asNameMap()[themeId] ?? SoundKit.candy;

  /// The pour note at [freq] (one of [scale]).
  Float32List note(double freq) => switch (this) {
    SoundKit.candy => pluck(freq),
    SoundKit.pastel => synthMusicBox(freq),
    SoundKit.jewel => synthHarp(freq),
    SoundKit.neon => synthWarmSynth(freq),
  };

  /// The three landing sounds, picked at random so landings never sound
  /// machine-made.
  List<double> get landFreqs => switch (this) {
    SoundKit.candy => const [2200, 2550, 2950],
    SoundKit.pastel => const [620, 700, 790],
    SoundKit.jewel => const [1180, 1320, 1480],
    SoundKit.neon => const [880, 990, 1110],
  };

  Float32List land(double freq) => switch (this) {
    SoundKit.candy => synthClink(freq),
    SoundKit.pastel => synthWoodTok(freq),
    SoundKit.jewel => synthCrystal(freq),
    SoundKit.neon => synthBlip(freq),
  };
}

double _attack(double t, double seconds) => t < seconds ? math.sin(t / seconds * math.pi / 2) : 1.0;

/// Partials above 9 kHz are left out (they screeched on phones).
double _partial(double freq, double ratio, double t) =>
    freq * ratio > 9000 ? 0 : math.sin(2 * math.pi * freq * ratio * t);

/// Adds [repeats] quieter copies of the sound after itself, like a small room.
Float32List _echo(Float32List dry, {double delay = 0.16, double feedback = 0.32, int repeats = 2}) {
  final d = (delay * sampleRate).round();
  final out = Float32List(dry.length + d * repeats)..setAll(0, dry);
  var gain = 1.0;
  for (var r = 1; r <= repeats; r++) {
    gain *= feedback;
    for (var i = 0; i < dry.length; i++) {
      out[i + d * r] += dry[i] * gain;
    }
  }
  return out;
}

/// A music box tine: a pure tone with a soft metallic overtone and a long,
/// gentle ring.
Float32List synthMusicBox(double freq) {
  final n = (sampleRate * 1.3).round();
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final body = math.sin(2 * math.pi * freq * t) * math.exp(-t * 3.2);
    final shine = _partial(freq, 3.0, t) * 0.12 * math.exp(-t * 9);
    final tine = _partial(freq, 4.2, t) * 0.05 * math.exp(-t * 22);
    out[i] = 0.4 * _attack(t, 0.003) * (body + shine + tine);
  }
  return finishOneShot(out, sampleRate);
}

/// A harp string, an octave lower than the kalimba: warm harmonics that
/// fade faster the higher they are.
Float32List synthHarp(double freq) {
  final f = freq / 2;
  final n = (sampleRate * 1.6).round();
  final out = Float32List(n);
  const amps = [1.0, 0.45, 0.22, 0.12, 0.06];
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    var v = 0.0;
    for (var h = 0; h < amps.length; h++) {
      v += amps[h] * _partial(f, h + 1.0, t) * math.exp(-t * (2.4 + h * 2.2));
    }
    out[i] = 0.42 * _attack(t, 0.006) * v;
  }
  return finishOneShot(out, sampleRate);
}

/// A warm synth: two slightly detuned voices with a few soft harmonics, a
/// rounded attack and a short echo.
Float32List synthWarmSynth(double freq) {
  final n = (sampleRate * 0.8).round();
  final dry = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    var v = 0.0;
    for (final detune in const [0.997, 1.003]) {
      final f = freq * detune;
      v += math.sin(2 * math.pi * f * t) + 0.3 * _partial(f, 2, t) + 0.12 * _partial(f, 3, t);
    }
    dry[i] = 0.26 * _attack(t, 0.012) * v * math.exp(-t * 4.5);
  }
  return finishOneShot(_echo(declick(dry, sampleRate, seconds: 0.03)), sampleRate);
}

/// A soft wooden "tok": a short hollow knock.
Float32List synthWoodTok(double freq) {
  final n = (sampleRate * 0.24).round();
  final out = Float32List(n);
  final rnd = math.Random(freq.round());
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final knock = math.sin(2 * math.pi * freq * t) * math.exp(-t * 24);
    final hollow = math.sin(2 * math.pi * freq * 1.58 * t) * 0.35 * math.exp(-t * 40);
    final tap = (rnd.nextDouble() * 2 - 1) * 0.05 * math.exp(-t * 400);
    // A 4 ms attack: soft as a fingertip, and no spike that sticks out
    // above the other themes' landings.
    out[i] = 0.35 * _attack(t, 0.004) * (knock + hollow + tap);
  }
  return finishOneShot(out, sampleRate, highPassHz: 80, tail: 0.02);
}

/// A warm crystal chime: harmonic partials, so it rings like a bell rather
/// than a tap on glass, kept low and quiet.
Float32List synthCrystal(double freq) {
  final n = (sampleRate * 0.9).round();
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final v =
        math.sin(2 * math.pi * freq * t) * math.exp(-t * 5.5) +
        _partial(freq, 2.0, t) * 0.3 * math.exp(-t * 9) +
        _partial(freq, 3.0, t) * 0.1 * math.exp(-t * 16);
    out[i] = 0.18 * _attack(t, 0.002) * v;
  }
  return finishOneShot(out, sampleRate);
}

/// A round blip that drops a little in pitch, with a short echo.
Float32List synthBlip(double freq) {
  final n = (sampleRate * 0.16).round();
  final dry = Float32List(n);
  var phase = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final f = freq * (1 + 0.5 * math.exp(-t * 60));
    phase += 2 * math.pi * f / sampleRate;
    dry[i] = 0.24 * _attack(t, 0.002) * math.sin(phase) * math.exp(-t * 22);
  }
  return finishOneShot(
    _echo(declick(dry, sampleRate, seconds: 0.01), delay: 0.12, feedback: 0.3),
    sampleRate,
    tail: 0.02,
  );
}

/// Marbles rolling down the glass: a soft low rumble with one bump per
/// marble, longer when more marbles pour.
Float32List synthRoll(int marbles) {
  final seconds = 0.14 + 0.07 * marbles;
  final n = (sampleRate * seconds).round();
  final out = Float32List(n);
  final rnd = math.Random(marbles);
  var low = 0.0, lower = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    // Two gentle low-pass stages keep only the rumble.
    low += 0.08 * ((rnd.nextDouble() * 2 - 1) - low);
    lower += 0.08 * (low - lower);
    var bumps = 0.0;
    for (var m = 0; m < marbles; m++) {
      final dt = t - 0.04 - m * 0.07;
      if (dt > 0) bumps += math.exp(-dt * 70) * math.sin(2 * math.pi * 320 * dt);
    }
    final env = _attack(t, 0.03) * (1 - t / seconds);
    out[i] = env * (2.2 * lower + 0.12 * bumps);
  }
  // The rumble itself sits below what a phone speaker plays; the high-pass
  // keeps only the part you can hear (and takes out the DC drift).
  return finishOneShot(out, sampleRate, highPassHz: 140, tail: 0.03);
}
