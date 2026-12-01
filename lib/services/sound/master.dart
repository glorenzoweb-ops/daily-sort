import 'dart:math' as math;
import 'dart:typed_data';

/// Mastering tools shared by every synthesized sound: loudness measured the
/// way broadcasters and streaming services do (ITU-R BS.1770 K-weighted
/// LUFS), so a kalimba, a harp and a soundscape that read the same number
/// also sound the same loudness, plus the small clean-up steps (DC blocking,
/// click-free fades) every sound gets before it ships.

/// The loudness every one-shot sound is mastered to (loudest 400 ms, in
/// LUFS). The mix then lives in one place: the gains in `sound.dart`.
const double oneShotLufs = -16;

/// The loudness every loop (soundscapes, the music pad) is mastered to
/// (integrated LUFS).
const double loopLufs = -24;

/// Never let a sample peak above this (about -1 dBFS), leaving the
/// limiter room and keeping MP3/AAC exports of the solve song clean.
const double peakCeiling = 0.89;

/// BS.1770 K-weighting: a high shelf (+4 dB above ~1.7 kHz, how the head
/// hears) and a high-pass at ~38 Hz (bass the ear barely counts).
Float64List kWeight(Float32List x, int rate) {
  final out = Float64List(x.length);
  var k = math.tan(math.pi * 1681.974450955533 / rate);
  const q1 = 0.7071752369554196;
  final vh = math.pow(10, 3.999843853973347 / 20).toDouble();
  final vb = math.pow(vh, 0.4996667741545416).toDouble();
  var a0 = 1 + k / q1 + k * k;
  final b = [(vh + vb * k / q1 + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q1 + k * k) / a0];
  final a = [2 * (k * k - 1) / a0, (1 - k / q1 + k * k) / a0];
  k = math.tan(math.pi * 38.13547087602444 / rate);
  const q2 = 0.5003270373238773;
  a0 = 1 + k / q2 + k * k;
  final c = [2 * (k * k - 1) / a0, (1 - k / q2 + k * k) / a0];
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0, z1 = 0.0, z2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = x[i];
    final y = b[0] * v + b[1] * x1 + b[2] * x2 - a[0] * y1 - a[1] * y2;
    x2 = x1;
    x1 = v;
    final z = y - 2 * y1 + y2 - c[0] * z1 - c[1] * z2;
    y2 = y1;
    y1 = y;
    z2 = z1;
    z1 = z;
    out[i] = z;
  }
  return out;
}

double _lufs(double meanSquare) => -0.691 + 10 * math.log(meanSquare + 1e-20) / math.ln10;

/// Mean squares of 400 ms blocks every [hopSeconds] (zero-padded, so a sound
/// shorter than a block still counts as one).
List<double> _blocks(Float32List x, int rate, double hopSeconds) {
  final w = kWeight(x, rate);
  final n = (0.4 * rate).round();
  final hop = math.max(1, (hopSeconds * rate).round());
  final sums = Float64List(math.max(w.length, n) + 1);
  for (var i = 0; i < sums.length - 1; i++) {
    sums[i + 1] = sums[i] + (i < w.length ? w[i] * w[i] : 0);
  }
  return [for (var s = 0; s + n < sums.length; s += hop) (sums[s + n] - sums[s]) / n];
}

/// The loudest 400 ms of [x] (EBU "momentary max"): how loud a short sound
/// feels.
double momentaryMaxLufs(Float32List x, int rate) => _lufs(_blocks(x, rate, 0.01).reduce(math.max));

/// BS.1770 integrated loudness (with its -70 LUFS and -10 LU gates): how
/// loud a loop feels over time.
double integratedLufs(Float32List x, int rate) {
  var z = _blocks(x, rate, 0.1).where((m) => _lufs(m) > -70).toList();
  if (z.isEmpty) return -100;
  final gate = _lufs(z.reduce((a, b) => a + b) / z.length) - 10;
  z = z.where((m) => _lufs(m) > gate).toList();
  return _lufs(z.reduce((a, b) => a + b) / z.length);
}

double peakOf(Float32List x) => x.fold(0.0, (m, v) => math.max(m, v.abs()));

/// Scales [x] in place so it measures [lufs] (momentary max for one-shots,
/// integrated for loops), but never peaks above [peakCeiling].
Float32List masterTo(Float32List x, int rate, {double lufs = oneShotLufs, bool loop = false}) {
  final now = loop ? integratedLufs(x, rate) : momentaryMaxLufs(x, rate);
  if (now < -90) return x;
  var gain = math.pow(10, (lufs - now) / 20).toDouble();
  final peak = peakOf(x);
  if (peak * gain > peakCeiling) gain = peakCeiling / peak;
  for (var i = 0; i < x.length; i++) {
    x[i] *= gain;
  }
  return x;
}

/// A gentle 2nd-order high-pass at [hz] (Butterworth): removes DC and the
/// sub-bass a phone speaker can't play anyway (it only eats headroom).
/// With [loop], the filter runs over the loop twice and keeps the second
/// pass, so the end flows into the start without a step.
Float32List highPass(Float32List x, int rate, double hz, {bool loop = false}) {
  final k = math.tan(math.pi * hz / rate);
  const q = math.sqrt1_2;
  final norm = 1 / (1 + k / q + k * k);
  final b0 = norm, b1 = -2 * norm, b2 = norm;
  final a1 = 2 * (k * k - 1) * norm, a2 = (1 - k / q + k * k) * norm;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var pass = loop ? 0 : 1; pass < 2; pass++) {
    for (var i = 0; i < x.length; i++) {
      final v = x[i];
      final y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = v;
      y2 = y1;
      y1 = y;
      if (pass == 1) x[i] = y;
    }
  }
  return x;
}

/// A gentle 2nd-order low-pass at [hz] (Butterworth), in place.
Float32List lowPass(Float32List x, int rate, double hz) {
  final k = math.tan(math.pi * hz / rate);
  const q = math.sqrt1_2;
  final norm = 1 / (1 + k / q + k * k);
  final b0 = k * k * norm, b1 = 2 * b0, b2 = b0;
  final a1 = 2 * (k * k - 1) * norm, a2 = (1 - k / q + k * k) * norm;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = x[i];
    final y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1;
    x1 = v;
    y2 = y1;
    y1 = y;
    x[i] = y;
  }
  return x;
}

/// Fades the last [seconds] out along a cosine, and the very first
/// samples in, so a sound never starts or stops with a click. A straight
/// line leaves a small kink in the waveform the ear can still catch.
Float32List declick(Float32List x, int rate, {double seconds = 0.04, double inSeconds = 0.0005}) {
  final n = x.length;
  final out = math.min(n, (seconds * rate).round());
  for (var i = 0; i < out; i++) {
    x[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / out);
  }
  final inn = math.min(n, (inSeconds * rate).round());
  for (var i = 0; i < inn; i++) {
    x[i] *= 0.5 - 0.5 * math.cos(math.pi * i / inn);
  }
  if (n > 0) x[n - 1] = 0;
  return x;
}

/// The finishing chain for a one-shot: DC out, no clicks, mastered loudness.
Float32List finishOneShot(Float32List x, int rate, {double highPassHz = 40, double tail = 0.04}) =>
    masterTo(declick(highPass(x, rate, highPassHz), rate, seconds: tail), rate);
