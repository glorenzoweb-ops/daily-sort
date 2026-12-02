import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'background.dart';
import 'log.dart';
import 'sound/ambience.dart';
import 'sound/cache.dart';
import 'sound/engine.dart';
import 'sound/engine_native.dart' if (dart.library.js_interop) 'sound/engine_web.dart';
import 'sound/kits.dart';
import 'sound/music.dart';
import 'sound/synth.dart';

/// Every color is a note. Each pour plays one, and your whole solve becomes a
/// little melody ("your solve song").
class Sounds {
  static bool enabled = true;
  static NoteEngine? _engine;

  static final _rnd = math.Random();

  /// The marble theme's instrument and landing sound. Candy's are loaded at
  /// start; another kit loads the first time its theme is picked.
  static SoundKit kit = SoundKit.candy;

  /// Where each loaded kit starts among the engine's sounds: its notes
  /// (one per [scale] step), then its three landing sounds.
  static final Map<SoundKit, int> _kitBase = {SoundKit.candy: 0};
  static const _landings = 3;
  static int get _base => _kitBase[kit] ?? 0;

  /// How many sounds the engine holds; loads run one after another so each
  /// kit knows where it starts.
  static int _loaded = 0;
  static Future<void> _loadQueue = Future.value();

  /// The chosen background soundscape. Browsers only allow audio to start
  /// from a tap, so a saved choice starts on the first tap ([wake]).
  static Ambience ambience = Ambience.off;
  static bool _ambiencePlaying = false;
  static final Map<Ambience, Float32List> _loops = {};

  // The mix. Every sound is mastered to the same loudness (see
  // master.dart), so these gains alone decide how loud each part plays,
  // in LUFS: pour notes -18; the music box -25 and the pad -31, well under
  // the game; landings -29 (felt more than heard); the soundscape -30.
  static const _ambienceVolume = 0.5;
  static const _musicVolume = 0.42;
  static const _landVolume = 0.22, _rollVolume = 0.16, _popVolume = 0.4, _bumpVolume = 0.4;

  /// The player's volume sliders, 0..1: pour sounds (notes, clinks, corks,
  /// chimes), the soundscape and the music.
  static double effectsLevel = 1, ambienceLevel = 1, musicLevel = 1;

  static void setEffectsLevel(double v) {
    effectsLevel = v.clamp(0.0, 1.0);
    enabled = effectsLevel > 0;
  }

  static void setAmbienceLevel(double v) {
    ambienceLevel = v.clamp(0.0, 1.0);
    _applyCalm(seconds: 0.3);
  }

  static void setMusicLevel(double v) {
    musicLevel = v.clamp(0.0, 1.0);
    try {
      if (_musicPlaying) _engine?.setLoopVolume('music', _musicVolume * musicLevel, seconds: 0.3);
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// Endless calm music: a slow pad plus a felt music box that wanders an
  /// octave below the pours (its own instrument, so it never sounds like a
  /// ball landing), never repeating the same way twice.
  static bool music = false;
  static bool _musicPlaying = false;
  static Float32List? _pad;
  static Timer? _melody;
  static int _melodyNote = 4;

  /// When the music started, on the audio clock: its chord, breath and
  /// beat all count from here, so the music box stays locked to the pad.
  static double _musicOrigin = 0;
  static double get _musicTime => (_engine?.now ?? 0) - _musicOrigin;

  /// Seconds into the music (its breath, chords and beat), or null until
  /// the pad is actually playing (its clock is reset when it starts). Unwind's breathing glow follows it.
  static double? get musicTime => _musicPlaying && _engine?.loopStartedAt('music') != null ? _musicTime : null;

  /// The music box notes ([_feltFreqs]) in each pad chord: Cadd9 (C D E G),
  /// Am7 (C E G A), Fmaj7 (C E A), G6 (D E G).
  static const _chordTones = [
    [0, 1, 2, 3, 5, 6, 7],
    [0, 2, 3, 4, 5, 7],
    [0, 2, 4, 5, 7],
    [1, 2, 3, 6, 7],
  ];

  /// How close the board is to solved, 0..1. The soundscape softens as you
  /// get there.
  static double _calm = 0;

  // One-shot sample indices after Candy's notes and clinks.
  static int get _sunrise => scale.length + _landings;
  static int get _pop => _sunrise + 1;
  static int get _bump => _pop + 1;

  /// The music's felt notes: C4 D4 E4 G4 A4 C5 D5 E5, below every pour.
  static int get _felt0 => _bump + 1;
  static const _feltFreqs = [261.63, 293.66, 329.63, 392.00, 440.00, 523.25, 587.33, 659.25];

  /// Marbles rolling down the glass, one sound for 1 to 5 marbles.
  static int get _roll0 => _felt0 + _feltFreqs.length;
  static const _rolls = 5;

  /// Each soundscape's accent (a drip, a log, a cricket), or none.
  static int get _accent0 => _roll0 + _rolls;
  static const _accented = [Ambience.rain, Ambience.fireplace, Ambience.night];
  static const _accentVolume = [0.12, 0.12, 0.1];

  /// A little give, so a sound heard fifty times a day is never twice the
  /// same: [cents] of pitch and [db] of loudness either way, at random.
  static double _vary(double cents) => math.pow(2, (_rnd.nextDouble() * 2 - 1) * cents / 1200).toDouble();
  static double _jitter(double db) => math.pow(10, (_rnd.nextDouble() * 2 - 1) * db / 20).toDouble();

  /// A cork pops into a finished tube, [delay] seconds from now.
  static void pop({double pan = 0, double delay = 0}) {
    if (!enabled) return;
    try {
      _engine?.play(_pop, _popVolume * effectsLevel * _jitter(1), delay: delay, speed: _vary(60), pan: pan);
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// Builds every sound without ever freezing the screen: the pour notes
  /// first (needed on the first tap), then the rest piece by piece in the
  /// background, then the saved soundscape and music so they start instantly.
  static Future<void> init() async {
    try {
      final e = createEngine();
      Future<void> load(List<Float32List> sounds) async {
        await e.load(sounds);
        _loaded += sounds.length;
      }

      const candy = SoundKit.candy;
      await load([for (final (i, f) in scale.indexed) await _make('note$i', candy.note, f)]);
      await load([for (final (i, f) in candy.landFreqs.indexed) await _make('clink$i', candy.land, f)]);
      _engine = e;
      await load([await _make('sunrise', _call, synthSunrise)]);
      await load([await _make('pop', _call, synthPop)]);
      await load([await _make('bump', _call, synthBump)]);
      await load([for (final (i, f) in _feltFreqs.indexed) await _make('felt$i', synthFelt, f)]);
      await load([for (var m = 1; m <= _rolls; m++) await _make('roll$m', synthRoll, m)]);
      await load([for (final a in _accented) await _make('accent_${a.name}', _accentSynth, a)]);
      if (kit != SoundKit.candy) await _loadKit(kit);
      await _prepareAmbience(ambience);
      if (music) await _preparePad();
    } catch (e) {
      // Sound is a nice-to-have; never block the game. But say so: a
      // silent catch here once hid an app with no sound at all.
      logQuietly('sound', e);
    }
  }

  /// After the first launch every sound comes from disk. [synth] runs on
  /// [input] in the background, so it must be a top-level or static
  /// function or a tear-off, never an inline closure (see [runInBackground]).
  static Future<Float32List> _make<A>(String key, Float32List Function(A) synth, A input) =>
      cachedSamples(key, () => runInBackground(synth, input));

  static Float32List _call(Float32List Function() synth) => synth();
  static Float32List _accentSynth(Ambience a) => synthAccent(a)!;
  static Future<Float32List> _padInBackground(Object? _) => synthPadAsync();

  /// Switches to a marble theme's sounds (loading them the first time).
  static void setKit(SoundKit k) {
    kit = k;
    if (_engine != null && !_kitBase.containsKey(k)) unawaited(_loadKit(k));
  }

  static Future<void> _loadKit(SoundKit k) => _loadQueue = _loadQueue.then((_) async {
    final e = _engine;
    if (e == null || _kitBase.containsKey(k)) return;
    try {
      final sounds = [
        for (final (i, f) in scale.indexed) await _make('${k.name}_note$i', k.note, f),
        for (final (i, f) in k.landFreqs.indexed) await _make('${k.name}_land$i', k.land, f),
      ];
      await e.load(sounds);
      _kitBase[k] = _loaded;
      _loaded += sounds.length;
    } catch (e) {
      logQuietly('sound', e);
    }
  });

  static Future<Float32List?> _prepareAmbience(Ambience a) async {
    if (a == Ambience.off) return null;
    return _loops[a] ??= await cachedSamples('ambience_${a.name}', () => runInBackground(synthAmbience, a));
  }

  static Future<Float32List>? _padJob;
  static Future<Float32List> _preparePad() async {
    final ready = _pad;
    if (ready != null) return ready;
    return _pad = await (_padJob ??= cachedSamples(
      'pad',
      () => hasBackgroundThread ? runInBackground(_padInBackground, null) : synthPadAsync(breathe),
    ));
  }

  /// The note a pour plays: its color, raised by how high it lands.
  static int noteFor(int color, int destSlot) => (color + destSlot).clamp(0, scale.length - 1);

  /// Plays step [index] of [scale] on the theme's instrument, [delay]
  /// seconds from now (on the audio clock). Like a real player, each note
  /// lands a touch softer or firmer (never out of tune).
  static void note(int index, {double volume = 0.8, double delay = 0, double pan = 0}) {
    if (!enabled) return;
    try {
      _engine?.play(
        _base + index.clamp(0, scale.length - 1),
        volume * effectsLevel * _jitter(0.7),
        delay: delay,
        pan: pan,
      );
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// A pour plays one note per marble, each a step higher than the one below
  /// it, so a filling tube climbs. Only a pour of several marbles adds a
  /// quiet roll down the glass: one sound at a time stays calm. [pan] puts
  /// the sound where the tube is.
  static void pour(int color, int destSlot, {int count = 1, double pan = 0}) {
    note(noteFor(color, destSlot), pan: pan);
    if (!enabled || _engine == null || count < 2) return;
    _oneShot(
      _roll0 + (count.clamp(1, _rolls) - 1),
      _rollVolume * effectsLevel * _jitter(1),
      speed: _vary(80),
      pan: pan,
    );
    for (var k = 1; k < count; k++) {
      note(noteFor(color, destSlot + k), volume: 0.45, delay: 0.07 * k, pan: pan);
    }
  }

  /// A finished tube plays its chord: notes rolling upward from the tube's
  /// own note, in an even, unhurried rhythm (130 ms a note; it was 80, a
  /// quick strum). Then the cork pops as it lands, on the same 130 ms grid
  /// (the chord's fifth step, 520 ms), scheduled on the audio clock too. It replaces the landing sound, and the
  /// cork pops after it.
  static void tubeComplete(int color, {double pan = 0}) {
    final root = noteFor(color, 0);
    note(root, volume: 0.5, pan: pan);
    for (final (k, step) in const [2, 4, 5].indexed) {
      note(root + step, volume: 0.5 - 0.06 * k, delay: 0.13 * (k + 1), pan: pan);
    }
    pop(pan: pan, delay: 0.13 * 4);
  }

  /// The solve: the soundscape softens and a warm chord rises. The music
  /// steps back for it (and the music box rests), so the chord and the
  /// winning notes aren't competing with a tune.
  static void solved() {
    if (ambience == Ambience.off && !music) return;
    final level = math.max(ambience == Ambience.off ? 0.0 : ambienceLevel, music ? musicLevel : 0.0);
    // After the last tube's chord and cork (520 ms), so the two rolls
    // don't smear into each other.
    try {
      _engine?.play(_sunrise, 0.56 * level, delay: 0.52);
    } catch (e) {
      logQuietly('sound', e);
    }
    _calm = 1;
    _applyCalm(seconds: 4);
    if (_musicPlaying) _duckMusic(const Duration(seconds: 5));
  }

  static Timer? _unduck;
  static void _duckMusic(Duration howLong) {
    try {
      // A slow glide down, not a drop: sudden changes are what grab
      // attention.
      _engine?.setLoopVolume('music', _musicVolume * musicLevel * 0.4, seconds: 1.5);
      _scheduleMelody(howLong);
      _unduck?.cancel();
      _unduck = Timer(howLong, () {
        if (_musicPlaying) _engine?.setLoopVolume('music', _musicVolume * musicLevel, seconds: 3);
      });
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// Report board progress (0 = fresh, 1 = solved). The soundscape fades
  /// down to 40% as the tubes fill, and comes back with a new puzzle.
  static void setCalm(double progress) {
    final p = progress.clamp(0.0, 1.0);
    if ((p - _calm).abs() < 0.01) return;
    _calm = p;
    _applyCalm(seconds: p == 0 ? 4 : 2.5);
  }

  static void _applyCalm({required double seconds}) {
    try {
      _engine?.setLoopVolume('ambience', _ambienceVolume * ambienceLevel * (1 - 0.6 * _calm), seconds: seconds);
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  static void _oneShot(int index, double volume, {double speed = 1, double pan = 0}) {
    try {
      _engine?.play(index, volume, speed: speed, pan: pan);
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// The notes of the little run that ends a solve, and the time between
  /// them (shared with the solve-song video).
  static const winNotes = [0, 2, 4, 7, 9];
  static const winGap = 0.14;

  static Future<void> win() async {
    for (final (k, n) in winNotes.indexed) {
      note(n, volume: 0.7, delay: winGap * k);
    }
    await Future<void>.delayed(Duration(milliseconds: (winGap * winNotes.length * 1000).round()));
  }

  /// That move can't be made: a soft felt bump, not a note (a wrong note
  /// would sound like part of the tune).
  static void invalid({double pan = 0}) {
    if (enabled) _oneShot(_bump, _bumpVolume * effectsLevel, speed: _vary(40), pan: pan);
  }

  /// The theme's landing sound (a glass clink for Candy): one of three,
  /// each time a little different in pitch and weight.
  static void clink({double pan = 0}) {
    if (!enabled) return;
    _oneShot(
      _base + scale.length + _rnd.nextInt(_landings),
      _landVolume * effectsLevel * _jitter(1.5),
      // Only a breath of pitch change: the three landings are tuned into
      // the key, and detuning them would clash with the notes.
      speed: _vary(15),
      pan: pan,
    );
  }

  /// Call from any tap: starts the saved soundscape once audio is allowed.
  static void wake() {
    if (!_ambiencePlaying && ambience != Ambience.off) setAmbience(ambience);
    if (!_musicPlaying && music) setMusic(true);
  }

  static void setMusic(bool on) {
    music = on;
    final e = _engine;
    if (e == null) return;
    try {
      if (!on) {
        e.stopLoop('music');
        _melody?.cancel();
        _melody = null;
        _musicPlaying = false;
        return;
      }
      _musicPlaying = true;
      _musicOrigin = e.now;
      unawaited(
        _preparePad().then((pad) {
          if (!music || !_musicPlaying) return;
          unawaited(
            e
                .playLoop('music', pad, padRate, _musicVolume * musicLevel)
                .then((_) => _musicOrigin = e.loopStartedAt('music') ?? e.now),
          );
        }),
      );
      // The kalimba can start right away; the pad fades in when it's ready.
      _scheduleMelody(const Duration(seconds: 2));
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// A felt music box on a slow, steady pulse (72 BPM, [beatSeconds]) that
  /// breathes with the pad: it climbs a little while the music swells,
  /// steps down while it settles, and rests at the bottom of each breath,
  /// where the chord changes. A steady pulse and gently predictable
  /// melody are typical of relaxation music (Tan et al. 2012, who also found
  /// that listeners' own liking mattered most);
  /// irregular timing reads as more urgent (Edworthy et al. 1991). Its
  /// small steps and choices still make every phrase new.
  static void _scheduleMelody(Duration wait) {
    _melodyAt(((_musicTime + wait.inMicroseconds / 1e6) / beatSeconds).ceil());
  }

  /// Wakes a little before [beat] and hands the engine the rest of the
  /// wait, so the notes land on the audio clock, not on the UI thread's
  /// timer (which wobbles by tens of milliseconds).
  static void _melodyAt(int beat) {
    _melody?.cancel();
    final due = beat * beatSeconds - _musicTime;
    _melody = Timer(Duration(microseconds: math.max(0, ((due - 0.15) * 1e6).round())), () {
      if (!music) return;
      final left = beat * beatSeconds - _musicTime;
      // The pad just started (a new origin), or the app slept: pick the
      // pulse up again
      // rather than catching up with a burst of notes.
      if (left > 0.3 || left < -0.1) return _scheduleMelody(Duration.zero);
      _playBeat(beat, math.max(0.0, left));
      _melodyAt(beat + 1);
    });
  }

  /// How likely a note is on each of the breath's 12 beats: mostly on the
  /// strong (even) beats, fullest at the top of the swell, thinning out as
  /// it settles, and three beats of rest at the bottom.
  static const _beatChance = [0.0, 0.3, 0.8, 0.4, 0.9, 0.4, 0.75, 0.3, 0.5, 0.0, 0.0, 0.0];

  static void _playBeat(int beat, double delay) {
    final pos = beat % 12;
    if (_rnd.nextDouble() >= _beatChance[pos]) return;
    final at = beat * beatSeconds;
    // Up while the breath fills (the first 4 s), down while it empties.
    final rising = pos * beatSeconds < 4;
    final step = (rising ? 1 : -1) * (_rnd.nextDouble() < 0.75 ? 1 : 2);
    _melodyNote = (_melodyNote + step).clamp(0, _feltFreqs.length - 1);
    // Settle on a note of the pad's chord, the way a player follows the
    // harmony; now and then a passing note.
    final chord = _chordTones[padChordAt(Duration(microseconds: (at * 1e6).round()))];
    if (!chord.contains(_melodyNote) && _rnd.nextDouble() < 0.85) {
      _melodyNote = chord.reduce((a, b) => (a - _melodyNote).abs() <= (b - _melodyNote).abs() ? a : b);
    }
    // A little to either side, like a music box on a shelf nearby, and a
    // touch louder at the top of the breath.
    final pan = (_rnd.nextDouble() * 2 - 1) * 0.2;
    final volume = (0.27 + 0.1 * breathAt(at) + _rnd.nextDouble() * 0.04) * musicLevel;
    _oneShotAt(_felt0 + _melodyNote, volume, delay: delay, pan: pan);
    // Now and then, at the top, a soft third below, like a second hand.
    if (pos == 4 && _rnd.nextDouble() < 0.2 && _melodyNote >= 2) {
      _oneShotAt(_felt0 + _melodyNote - 2, 0.15 * musicLevel, delay: delay, pan: pan);
    }
  }

  static void _oneShotAt(int index, double volume, {double delay = 0, double pan = 0}) {
    try {
      _engine?.play(index, volume, delay: delay, pan: pan);
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  static void setAmbience(Ambience a) {
    ambience = a;
    final e = _engine;
    if (e == null) return;
    try {
      if (a == Ambience.off) {
        e.stopLoop('ambience');
        _accent?.cancel();
        _ambiencePlaying = false;
        return;
      }
      _ambiencePlaying = true;
      _scheduleAccent(const Duration(seconds: 3));
      unawaited(
        _prepareAmbience(a).then((samples) {
          if (samples == null || ambience != a) return;
          unawaited(e.playLoop('ambience', samples, ambienceRate, _ambienceVolume * ambienceLevel * (1 - 0.6 * _calm)));
        }),
      );
    } catch (e) {
      logQuietly('sound', e);
    }
  }

  /// Drops the soundscape's accent (a big drip, a log settling, a near
  /// cricket) in at a random moment, pitch and place, so the loop under it
  /// never sounds like a loop.
  static Timer? _accent;
  static void _scheduleAccent(Duration wait) {
    _accent?.cancel();
    _accent = Timer(wait, () {
      final a = ambience;
      final i = _accented.indexOf(a);
      if (!_ambiencePlaying || i < 0) return;
      _oneShot(
        _accent0 + i,
        _accentVolume[i] * ambienceLevel * (1 - 0.6 * _calm) * _jitter(4),
        speed: _vary(150),
        pan: (_rnd.nextDouble() * 2 - 1) * 0.6,
      );
      final (lo, hi) = accentGap(a);
      _scheduleAccent(Duration(milliseconds: ((lo + _rnd.nextDouble() * (hi - lo)) * 1000).round()));
    });
  }
}
