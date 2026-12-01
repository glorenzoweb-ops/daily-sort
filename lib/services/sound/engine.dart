import 'dart:typed_data';

/// Plays pre-synthesized sounds. Implemented per platform.
abstract class NoteEngine {
  /// One-shot sounds (notes, clinks, chimes, the solve chord) at [sampleRate].
  Future<void> load(List<Float32List> notes);

  /// Plays sound [note]. [delay] (seconds) schedules it on the audio clock,
  /// sample-accurately, so quick runs of notes keep an even rhythm (timers
  /// on the UI thread wobble by tens of milliseconds). [speed] shifts pitch
  /// and length together; [pan] places it from left (-1) to right (1).
  void play(int note, double volume, {double delay = 0, double speed = 1, double pan = 0});

  /// Starts a looping background sound on [channel] (replacing whatever that
  /// channel played). Channels mix: a soundscape and music can play together.
  Future<void> playLoop(String channel, Float32List samples, int rate, double volume);
  void stopLoop(String channel);

  /// The audio clock, in seconds: when a sound played now would start.
  /// Music keeps its beat on this clock, not on the UI thread's timers.
  double get now;

  /// When the loop on [channel] started, on the audio clock ([now]).
  double? loopStartedAt(String channel);

  /// Glides a looping channel to [volume] over [seconds].
  void setLoopVolume(String channel, double volume, {double seconds = 2.5});
}
