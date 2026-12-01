import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../game/board.dart';
import '../game/game_controller.dart';
import '../services/feedback.dart';
import '../services/sound.dart';
import '../services/sound/music.dart' show breathAt;
import 'ambient_clock.dart';
import 'motion.dart';
import 'outfits.dart';
import 'palette.dart';
import 'perf_log.dart';

part 'board_painter.dart';
part 'board_pieces.dart';
part 'board_sprites.dart';

/// Geometry for laying tubes out in one row, sized to the available width.
class BoardLayout {
  final Size size;
  final int tubes;
  final int capacity;
  late final double tubeW, gap, ball, tubeH, tubeTop, x0, liftY;

  BoardLayout(this.size, this.tubes, this.capacity) {
    // Width decides on busy days: tight gaps make every tube (and ball) a
    // little bigger, with a 16 pt margin so the row never touches the
    // edges. Fewer tubes may grow a bit larger too.
    const maxTube = 80.0, gapRatio = 0.2;
    tubeW = math.min(
      math.min(maxTube, (size.width - 32) / (tubes + (tubes - 1) * gapRatio)),
      size.height / (capacity * 0.8 + 1.5), // fits short phones too
    );
    gap = tubeW * gapRatio;
    ball = tubeW * 0.8;
    tubeH = capacity * ball + ball * 0.42;
    final rowW = tubes * tubeW + (tubes - 1) * gap;
    x0 = (size.width - rowW) / 2;
    // Center the tubes (plus the lift space above them) vertically.
    tubeTop = math.max(ball * 1.2, (size.height - tubeH + ball * 0.9) / 2);
    liftY = tubeTop - ball * 0.85;
  }

  double cx(int i) => x0 + i * (tubeW + gap) + tubeW / 2;
  Rect tubeRect(int i) => Rect.fromLTWH(x0 + i * (tubeW + gap), tubeTop, tubeW, tubeH);
  double slotY(int k) => tubeTop + tubeH - ball * 0.21 - ball / 2 - k * ball;

  int? hit(Offset p) {
    for (var i = 0; i < tubes; i++) {
      final r = tubeRect(i).inflate(gap / 2);
      if (p.dx >= r.left && p.dx <= r.right && p.dy >= liftY - ball) return i;
    }
    return null;
  }
}

/// The interactive board: draws tubes and balls and runs all the juice
/// (lift, arc-and-drop pour, squash, shake, glow, win bounce).
class BoardView extends StatefulWidget {
  final GameController game;
  final VoidCallback? onWinAnimationDone;

  /// Unwind mode: a soft glow that breathes at ~6 breaths a minute.
  final bool breathe;
  const BoardView({super.key, required this.game, this.onWinAnimationDone, this.breathe = false});

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with TickerProviderStateMixin {
  late final AnimationController _lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 170));
  late final AnimationController _pour = AnimationController(vsync: this);
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _win = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  // A clock that always runs, for idle life (breathing, blinking), jelly
  // wobble and particles.
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  final Map<int, double> _landAt = {}; // tube → time of last landing
  final List<_Spark> _sparks = [];
  double _pickyNoteAt = -10;
  double _shakeAt = -10; // screen shake start
  final _rnd = math.Random();

  int? _liftTube; // tube whose top ball is lifted (or dropping back)
  Poured? _pending;
  int? _shakeTube;
  int? _glowTube;
  final _Sprites _sprites = _Sprites();
  BoardLayout? _layout;

  @override
  void initState() {
    super.initState();
    // Full frame rate only while something moves. When everything is still,
    // the ticker sleeps (no frames at all) and the idle life (breathing,
    // blinking) follows the shared 20 fps clock, on the same frames as the
    // sky. On the web every frame redraws the whole screen, so this matters.
    _ticker = createTicker((_) {
      final t = _now;
      _sparks.removeWhere((s) => t - s.born > 1.3);
      if (_busy(t)) {
        _time.value = t;
      } else {
        _ticker.muted = true;
        _time.value = t;
      }
    })..start();
    AmbientClock.instance.addListener(_onAmbient);
    for (final c in [_lift, _pour, _shake, _glow, _win]) {
      c.addStatusListener((s) {
        if (s == AnimationStatus.forward || s == AnimationStatus.reverse) _wake();
      });
    }
    _pour.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finishPour();
    });
    _win.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onWinAnimationDone?.call();
    });
    widget.game.addListener(_onGame);
    _reportCalm();
  }

  @override
  void didUpdateWidget(covariant BoardView old) {
    super.didUpdateWidget(old);
    if (old.game != widget.game) {
      old.game.removeListener(_onGame);
      widget.game.addListener(_onGame);
      _reportCalm();
    }
  }

  final Stopwatch _clock = Stopwatch()..start();
  double get _now => _clock.elapsedMicroseconds / 1e6;

  /// Back to full frame rate (a pour, a landing, a burst…).
  void _wake() => _ticker.muted = false;

  void _onAmbient() {
    // Reduce motion: balls stop breathing, so idle frames aren't needed
    // (the Unwind breathing glow keeps going).
    if (Motion.reduced && !widget.breathe) return;
    if (_ticker.muted) _time.value = _now;
  }

  bool _busy(double t) {
    if (_pour.isAnimating || _lift.isAnimating || _shake.isAnimating || _glow.isAnimating || _win.isAnimating) {
      return true;
    }
    if (_sparks.isNotEmpty || t - _shakeAt < 0.4 || t - _pickyNoteAt < 1.7) return true;
    for (final at in _landAt.values) {
      if (t - at < 0.9) return true;
    }
    return false;
  }

  void _onGame() {
    final t = PerfLog.start();
    _onGameNow();
    PerfLog.stop('board: update', t);
  }

  void _onGameNow() {
    // Undo / restart change the board without a tap: drop any animation.
    if (_pending != null && widget.game.history.isEmpty) {
      _pour.stop();
      _pending = null;
    }
    if (widget.game.selected == null && _lift.value > 0 && _pending == null) {
      _lift.reverse();
    }
    _reportCalm();
    _wake();
    setState(() {});
  }

  /// The soundscape softens as tubes complete (and returns with a new board).
  void _reportCalm() {
    final b = widget.game.board;
    final colors = widget.game.puzzle.colors;
    var done = 0;
    for (var i = 0; i < b.tubeCount; i++) {
      if (b.isTubeComplete(i)) done++;
    }
    PerfLog.time('sound: calm fade', () => Sounds.setCalm(done / colors));
  }

  @override
  void dispose() {
    widget.game.removeListener(_onGame);
    for (final c in [_lift, _pour, _shake, _glow, _win]) {
      c.dispose();
    }
    _ticker.dispose();
    AmbientClock.instance.removeListener(_onAmbient);
    _time.dispose();
    _sprites.dispose();
    super.dispose();
  }

  void _finishPour() => PerfLog.time('landing (all)', _finishPourNow);

  void _finishPourNow() {
    final p = _pending;
    if (p == null) return;
    _pending = null;
    // One tap per landing: the strongest thing that happened.
    PerfLog.time('haptic (send)', () {
      if (p.won) {
        unawaited(Haptics.win());
      } else if (p.completedTube) {
        Haptics.tubeComplete();
      } else {
        Haptics.land();
      }
    });
    // A finished tube's chord takes the place of the landing sound.
    if (!p.completedTube) PerfLog.time('sound: clink', () => Sounds.clink(pan: _panOf(p.move.to)));
    _landAt[p.move.to] = _now;
    _splash(p.move.to, p.color, p.before.tubes[p.move.to].length + p.count - 1);
    _wake();
    if (p.completedTube) {
      // The chord, then the cork's pop as it lands (both on the audio clock).
      PerfLog.time('sound: tube done', () => Sounds.tubeComplete(p.color, pan: _panOf(p.move.to)));
      _glowTube = p.move.to;
      _glow.forward(from: 0);
      PerfLog.time('board: confetti', () => _burst(p.move.to, p.color));
    }
    if (p.before.lockRemaining == 1) {
      // The locked tube just opened.
      Haptics.tubeComplete();
      Sounds.note(7, volume: 0.5);
    }
    if (p.won) {
      PerfLog.time('sound: solved', Sounds.solved);
      _win.forward(from: 0);
    }
    setState(() {});
  }

  /// A few droplets of the ball's color hop up where it lands.
  void _splash(int tube, int color, int slot) {
    final L = _layout;
    if (L == null || Motion.reduced) return;
    final origin = Offset(L.cx(tube), L.slotY(slot) - L.ball * 0.4);
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + (i - 2) * 0.42 + (_rnd.nextDouble() - 0.5) * 0.2;
      final v = L.ball * (1.6 + _rnd.nextDouble() * 1.2);
      _sparks.add(
        _Spark(origin, Offset(math.cos(a), math.sin(a)) * v, _now, Palette.balls[color], L.ball * 0.06, true, 0),
      );
    }
  }

  /// Confetti puff out of a tube that just completed, plus a tiny shake.
  void _burst(int tube, int color) {
    final L = _layout;
    if (L == null || Motion.reduced) return;
    final origin = Offset(L.cx(tube), L.tubeTop);
    for (var i = 0; i < 18; i++) {
      final a = -math.pi / 2 + (_rnd.nextDouble() - 0.5) * 2.2;
      final v = L.ball * (3.5 + _rnd.nextDouble() * 4.5);
      _sparks.add(
        _Spark(
          origin,
          Offset(math.cos(a), math.sin(a)) * v,
          _now,
          i % 4 == 0 ? Palette.gold : Palette.balls[color],
          L.ball * (0.08 + _rnd.nextDouble() * 0.1),
          _rnd.nextBool(),
          _rnd.nextDouble() * 6,
        ),
      );
    }
    _shakeAt = _now;
    _wake();
  }

  void _onTap(Offset pos) => PerfLog.time('tap (all)', () => _onTapNow(pos));

  void _onTapNow(Offset pos) {
    Sounds.wake();
    final layout = _layout;
    if (layout == null) return;
    final tube = layout.hit(pos);
    if (tube == null) {
      if (widget.game.selected != null) {
        widget.game.tap(widget.game.selected!); // tap outside = put it back
      }
      return;
    }
    if (_pending != null) {
      _pour.stop();
      _finishPour();
    }
    final g = widget.game;
    final from = g.selected;
    final wrongForPicky =
        from != null && g.board.isPicky(tube) && from != tube && g.board.topColor(from) != g.board.rules.pickyColor;
    final out = PerfLog.time('game: move + save', () => g.tap(tube));
    // Say why the picky tube said no: it only takes its own color.
    if (wrongForPicky && out is Invalid) _pickyNoteAt = _now;
    _announce(out);
    switch (out) {
      case Selected(:final tube):
        Haptics.select();
        _liftTube = tube;
        _lift.forward(from: 0);
      case Deselected():
        Haptics.select();
        _lift.reverse();
      case Poured():
        // Play the note right away: browsers only allow audio in a tap.
        PerfLog.time(
          'sound: pour',
          () =>
              Sounds.pour(out.color, out.before.tubes[out.move.to].length, count: out.count, pan: _panOf(out.move.to)),
        );
        _pending = out;
        final ms = 330 + 70 * (out.count - 1);
        _pour.duration = Duration(milliseconds: ms);
        _pour.forward(from: 0);
        _lift.value = 0;
      case Invalid(:final tube):
        Haptics.invalid();
        Sounds.invalid(pan: _panOf(tube));
        _shakeTube = tube;
        _shake.forward(from: 0);
        _lift.reverse();
      case Ignored():
        break;
    }
  }

  /// Where tube [i] sits, left (-0.4) to right (0.4): its sounds come from
  /// there (on stereo speakers and headphones), never hard to one side.
  double _panOf(int i) {
    final L = _layout;
    if (L == null || L.size.width <= 0) return 0;
    return ((L.cx(i) / L.size.width) * 2 - 1).clamp(-1.0, 1.0) * 0.4;
  }

  /// Tells a screen reader what a tap did.
  void _announce(TapOutcome out) {
    if (!(MediaQuery.maybeAccessibleNavigationOf(context) ?? false)) return;
    final b = widget.game.board;
    final String msg;
    switch (out) {
      case Selected(:final tube):
        msg = 'Picked up ${ballName(b.tubes[tube].last)} from tube ${tube + 1}';
      case Deselected():
        msg = 'Put it back';
      case Poured():
        final name = ballName(out.color);
        msg = [
          'Poured ${out.count == 1 ? name : '${out.count} $name'} into tube ${out.move.to + 1}',
          if (out.completedTube) 'Tube done',
          if (out.won) 'Solved!',
          if (!out.won && widget.game.status == GameStatus.outOfMoves) 'Out of moves',
        ].join('. ');
      case Invalid():
        msg = "Can't pour there";
      case Ignored():
        return;
    }
    unawaited(SemanticsService.sendAnnouncement(View.of(context), msg, Directionality.of(context)));
  }

  /// What a screen reader says for tube [i].
  String _describe(int i) {
    final g = widget.game;
    final b = g.board;
    final t = b.tubes[i];
    final parts = <String>['Tube ${i + 1} of ${b.tubeCount}'];
    parts.add(t.isEmpty ? 'empty' : 'bottom to top: ${t.map(ballName).join(', ')}');
    if (b.isTubeComplete(i)) {
      parts.add('done');
    } else if (t.isNotEmpty) {
      final free = b.capacity - t.length;
      parts.add(free == 0 ? 'full' : '$free ${free == 1 ? 'space' : 'spaces'} free');
    }
    if (b.isLocked(i)) {
      parts.add('locked, opens after ${b.lockRemaining} more ${b.lockRemaining == 1 ? 'move' : 'moves'}');
    }
    if (b.isPicky(i)) parts.add('only takes ${ballName(b.rules.pickyColor)}');
    if (g.selected == i) parts.add('picked up');
    final h = g.hint;
    if (h != null && h.from == i) parts.add('hint: pick up from here');
    if (h != null && h.to == i) parts.add('hint: pour here');
    return parts.join('. ');
  }

  int _look = Palette.look;

  @override
  Widget build(BuildContext context) {
    // A new look (theme, ball colors, dark mode): redraw the cached images,
    // keeping the board and its animations as they are.
    if (_look != Palette.look) {
      _look = Palette.look;
      _sprites.dispose();
    }
    final game = widget.game;
    return LayoutBuilder(
      builder: (context, c) {
        final layout = BoardLayout(c.biggest, game.board.tubeCount, game.board.capacity);
        _layout = layout;
        return RepaintBoundary(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (d) => _onTap(d.localPosition),
            child: Stack(
              children: [
                // For screen readers: one button per tube, over the drawing.
                for (var i = 0; i < game.board.tubeCount; i++)
                  Positioned.fromRect(
                    // The same area a finger can tap, so the target is as wide as the tube plus its gap.
                    rect: layout.tubeRect(i).inflate(layout.gap / 2),
                    child: Semantics(
                      button: true,
                      selected: game.selected == i,
                      label: _describe(i),
                      onTap: () => _onTap(layout.tubeRect(i).center),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ExcludeSemantics(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_lift, _pour, _shake, _glow, _win, _time]),
                    builder: (context, _) => CustomPaint(
                      size: c.biggest,
                      painter: _BoardPainter(
                        sprites: _sprites,
                        dpr: MediaQuery.devicePixelRatioOf(context),
                        layout: layout,
                        board: _pending?.before ?? game.board,
                        pending: _pending,
                        pourT: _pour.value,
                        liftTube: _liftTube,
                        liftT: (Motion.reduced ? Curves.easeOut : Curves.easeOutBack).transform(
                          _lift.value.clamp(0.0, 1.0),
                        ),
                        shakeTube: _shakeTube,
                        shakeT: _shake.value,
                        glowTube: _glowTube,
                        glowT: _glow.value,
                        winT: _win.isAnimating || _win.isCompleted
                            ? _win.value
                            : (game.status == GameStatus.won ? 1.0 : 0.0),
                        won: game.status == GameStatus.won && _pending == null,
                        time: _time.value,
                        breathTime: Sounds.musicTime ?? _time.value,
                        landAt: _landAt,
                        sparks: _sparks,
                        shakeAt: _shakeAt,
                        pickyNoteAt: _pickyNoteAt,
                        lookTube: _pending?.move.to ?? game.selected,
                        breathe: widget.breathe,
                        idle: _ticker.muted,
                        hint: _pending == null ? game.hint : null,
                        selected: game.selected,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
