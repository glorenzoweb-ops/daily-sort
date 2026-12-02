import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../game/board.dart';
import '../ui/share_cards.dart';
import 'background.dart';
import 'log.dart';
import 'sound.dart';
import 'sound/kits.dart';
import 'sound/synth.dart';

/// The solve as a short story video: the moves replay on the shelf while the
/// painting draws itself and the solve song plays, then the finished card
/// holds for a moment. Encoded on the iPhone (AVFoundation), so it's only
/// offered there.
class SolveClip {
  static const _channel = MethodChannel('daily_sort/clip');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static const width = 720, height = 1280, fps = 24;

  /// Seconds per move, before the first move, and on the finished card.
  static const perMove = 0.32, intro = 0.6, outro = 1.8;

  /// Makes the video and returns its file path (null if it failed).
  /// [onProgress] goes from 0 to 1.
  static Future<String?> make(
    ShareCardData d,
    BoardState start,
    List<Move> path, {
    ValueChanged<double>? onProgress,
  }) async {
    final boards = [start];
    for (final m in path) {
      boards.add(boards.last.apply(m));
    }
    final notes = [for (final p in d.pours) noteIndex(p.color, p.destSlot)];
    final kit = Sounds.kit;
    final audio = await runInBackground(_song, (notes, kit));
    final total = intro + perMove * path.length + outro;
    final frames = (total * fps).ceil();
    try {
      await _channel.invokeMethod<void>('start', {
        'width': width,
        'height': height,
        'fps': fps,
        'audio': audio,
        'sampleRate': sampleRate,
      });
      var rendered = false;
      int? lastMove;
      for (var f = 0; f < frames; f++) {
        final t = f / fps;
        final moved = ((t - intro) / perMove).floor() + 1;
        final done = t >= intro + perMove * path.length;
        final int? at = done ? null : moved.clamp(0, path.length);
        // The picture only changes when a move lands: in between, the
        // iPhone repeats the last one (no pixels cross over).
        if (!rendered || at != lastMove) {
          final pixels = await renderClipFrame(
            d,
            atMove: at,
            tubes: [for (final tube in boards[at ?? path.length].tubes) List.of(tube)],
            size: Size(width.toDouble(), height.toDouble()),
          );
          rendered = true;
          lastMove = at;
          await _channel.invokeMethod<void>('frame', pixels);
        } else {
          await _channel.invokeMethod<void>('repeat');
        }
        onProgress?.call((f + 1) / frames);
      }
      return await _channel.invokeMethod<String>('finish');
    } catch (_) {
      try {
        await _channel.invokeMethod<void>('cancel');
      } catch (e) {
        logQuietly('clip', e);
      }
      return null;
    }
  }

  /// The pour note for a color landing at a height (as in the game).
  static int noteIndex(int color, int destSlot) => (color + destSlot).clamp(0, scale.length - 1);

  /// The solve song as 16-bit mono PCM: one note per move on the theme's
  /// instrument, then the little win run, timed with the video.
  static Uint8List _song((List<int>, SoundKit) a) => songPcm(a.$1, kit: a.$2);

  static Uint8List songPcm(List<int> notes, {SoundKit kit = SoundKit.candy}) {
    final plucks = <int, Float32List>{};
    Float32List note(int i) => plucks[i] ??= kit.note(scale[i]);
    final total = intro + perMove * notes.length + outro;
    final mix = Float32List((total * sampleRate).ceil());
    void add(int i, double at, double volume) {
      final s = note(i);
      final o = (at * sampleRate).round();
      for (var k = 0; k < s.length && o + k < mix.length; k++) {
        mix[o + k] += s[k] * volume;
      }
    }

    for (var n = 0; n < notes.length; n++) {
      add(notes[n], intro + perMove * n, 0.8);
    }
    final end = intro + perMove * notes.length;
    for (final (k, i) in Sounds.winNotes.indexed) {
      add(i, end + 0.15 + k * Sounds.winGap, 0.7);
    }
    final out = ByteData(mix.length * 2);
    for (var k = 0; k < mix.length; k++) {
      // A soft limit, then 16-bit.
      final v = mix[k];
      final soft = v / (1 + v.abs() * 0.6);
      out.setInt16(k * 2, (soft.clamp(-1.0, 1.0) * 32000).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }
}
