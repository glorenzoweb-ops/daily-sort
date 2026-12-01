import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import 'palette.dart';
import 'rolling_number.dart';
import 'squish.dart';
import 'styles.dart';

/// "Back to today" while replaying an archive puzzle.
class TodayPill extends StatelessWidget {
  final VoidCallback onTap;
  const TodayPill({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Squish(
    child: Material(
      color: Palette.card,
      shape: StadiumBorder(side: BorderSide(color: Palette.tubeStroke, width: 2)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.today_rounded, size: 20, color: Palette.ink),
              const SizedBox(width: 6),
              Text(
                'Today',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Palette.ink),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class MovesPill extends StatelessWidget {
  final int used;
  final int? limit; // null in Unwind: no limit
  final bool warn;
  const MovesPill({super.key, required this.used, required this.limit, this.warn = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: limit == null ? '$used moves' : '$used of $limit moves used',
      excludeSemantics: true,
      child: _pill(),
    );
  }

  Widget _pill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF34344F), Palette.navy],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0x33FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x40241A10), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'MOVES  ',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1),
          ),
          RollingNumber(
            used,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: warn ? const Color(0xFFFF8A7A) : Palette.gold,
            ),
          ),
          if (limit != null)
            Text(
              ' / $limit',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
            ),
        ],
      ),
    );
  }
}

class GameBottomBar extends StatelessWidget {
  final GameController game;
  final VoidCallback onResults;
  final VoidCallback onNext;
  final VoidCallback onHint;
  final String hintLabel;

  /// Starts over. The screen wraps [GameController.restart] so a mistaken
  /// tap can be taken back.
  final VoidCallback onRestart;
  const GameBottomBar({
    super.key,
    required this.game,
    required this.onResults,
    required this.onNext,
    required this.onHint,
    required this.hintLabel,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final g = game;
    Widget child;
    switch (g.status) {
      case GameStatus.won:
        final practice = g.puzzle.isPractice;
        child = Row(
          key: const ValueKey('won'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Squish(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  elevation: 4,
                  shadowColor: const Color(0x66C08A1E),
                  backgroundColor: Palette.gold,
                  foregroundColor: Palette.ink,
                  minimumSize: const Size(170, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  textStyle: Palette.body(size: 17, weight: FontWeight.w900),
                ),
                onPressed: onNext,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Next puzzle'),
              ),
            ),
            const SizedBox(width: 12),
            Squish(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Palette.card,
                  foregroundColor: Palette.ink,
                  minimumSize: const Size(120, 56),
                  side: BorderSide(color: Palette.tubeStroke, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  textStyle: Palette.body(size: 17, weight: FontWeight.w900),
                ),
                onPressed: onResults,
                icon: const Icon(Icons.brush_rounded),
                label: Text(practice ? 'Painting' : 'My painting'),
              ),
            ),
          ],
        );
      case GameStatus.outOfMoves:
        child = Column(
          key: const ValueKey('out'),
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Out of moves!',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Palette.danger),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RoundAction(Icons.undo_rounded, 'Undo', g.undo),
                const SizedBox(width: 18),
                RoundAction(Icons.refresh_rounded, 'Try again', g.restart, primary: true),
              ],
            ),
          ],
        );
      case GameStatus.playing when g.stuck:
        // Nothing can pour anywhere: say so, instead of letting the player
        // tap around wondering what's wrong.
        child = Column(
          key: const ValueKey('stuck'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('No moves left from here', style: Styles.title),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RoundAction(Icons.undo_rounded, 'Undo', g.canUndo ? g.undo : null, primary: true),
                const SizedBox(width: 18),
                RoundAction(Icons.refresh_rounded, 'Restart', onRestart),
              ],
            ),
          ],
        );
      case GameStatus.playing:
        child = Row(
          key: const ValueKey('play'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RoundAction(Icons.undo_rounded, 'Undo', g.canUndo ? g.undo : null),
            const SizedBox(width: 18),
            RoundAction(
              hintLabel == 'More hints' && g.hint == null && g.hintUndo == 0
                  ? Icons.lock_rounded
                  : Icons.lightbulb_rounded,
              hintLabel,
              onHint,
              glow: g.hint != null || g.hintUndo > 0,
            ),
            const SizedBox(width: 18),
            RoundAction(Icons.refresh_rounded, 'Restart', g.history.isNotEmpty ? onRestart : null),
          ],
        );
    }
    return SizedBox(
      height: 110,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.2), end: Offset.zero).animate(a),
              child: c,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  /// Lit up in gold (a hint is showing).
  final bool glow;
  const RoundAction(this.icon, this.label, this.onTap, {super.key, this.primary = false, this.glow = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    // Faded with colors rather than an Opacity layer, which would cost an
    // offscreen pass on every frame.
    final ink = enabled ? Palette.ink : Palette.ink.withValues(alpha: 0.35);
    final soft = enabled ? Palette.inkSoft : Palette.inkSoft.withValues(alpha: 0.45);
    // One button for screen readers: the circle and its label together.
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: _body(ink, soft, enabled),
    );
  }

  Widget _body(Color ink, Color soft, bool enabled) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Squish(
          child: Material(
            elevation: enabled ? 3 : 0,
            shadowColor: const Color(0x66241A10),
            color: primary ? ink : (glow ? Palette.gold : Palette.card),
            shape: CircleBorder(
              side: BorderSide(
                color: enabled ? Palette.tubeStroke : Palette.tubeStroke.withValues(alpha: 0.5),
                width: 2,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 58,
                height: 58,
                child: Icon(icon, size: 28, color: primary ? Palette.onInk : (glow ? Palette.navy : ink)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: soft),
        ),
      ],
    );
  }
}

class IconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const IconBtn(this.icon, this.tooltip, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) => Squish(
    pressedScale: 0.82,
    child: IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, size: 28, color: Palette.ink),
    ),
  );
}

class LoadingView extends StatelessWidget {
  final bool unwind;
  final VoidCallback? onBack;
  const LoadingView({super.key, this.unwind = false, this.onBack});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (onBack != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ModeSwitch(unwind: unwind, onChanged: (u) => u ? null : onBack!()),
        ),
      Expanded(
        child: Center(
          child: Text(
            unwind ? 'Mixing a calm puzzle…' : 'Mixing today\'s colors…',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.inkSoft),
          ),
        ),
      ),
    ],
  );
}

/// The Daily / Unwind switch at the top: a pill with a sliding highlight.
class ModeSwitch extends StatelessWidget {
  final bool unwind;
  final ValueChanged<bool> onChanged;
  const ModeSwitch({super.key, required this.unwind, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // 44 pt tall: Apple's smallest comfortable tap target.
    const segW = 84.0, h = 44.0;
    Widget seg(bool isUnwind, IconData icon, String label) {
      final on = unwind == isUnwind;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(isUnwind),
          child: SizedBox(
            width: segW,
            height: h,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: on ? (unwind ? Colors.white : Palette.onInk) : Palette.ink),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: on ? (unwind ? Colors.white : Palette.onInk) : Palette.ink,
                        fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                      ),
                      child: Text(label),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Squish(
      pressedScale: 0.95,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Palette.card.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(h),
          border: Border.all(color: Palette.tubeStroke, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x22241A10), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              left: unwind ? segW : 0,
              top: 0,
              width: segW,
              height: h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: unwind ? const Color(0xFF1E7F60) : Palette.ink,
                  borderRadius: BorderRadius.circular(h),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [seg(false, Icons.wb_sunny_rounded, 'Daily'), seg(true, Icons.spa_rounded, 'Unwind')],
            ),
          ],
        ),
      ),
    );
  }
}

/// Explains today's rule twist in one line.
class TwistChip extends StatelessWidget {
  final DailyPuzzle puzzle;
  const TwistChip({super.key, required this.puzzle});

  @override
  Widget build(BuildContext context) {
    final b = puzzle.start;
    final (IconData? icon, String text, Color color) = switch (puzzle.twist) {
      Twist.pickyTube => (
        Icons.filter_alt_rounded,
        'Picky tube: only takes ${colorName(b.rules.pickyColor)}',
        Palette.balls[b.rules.pickyColor],
      ),
      Twist.lockedTube => (Icons.lock_rounded, 'Locked tube opens after ${b.rules.unlockAfter} moves', Palette.ink),
      Twist.tallTubes => (Icons.straighten_rounded, 'Tall tubes: 5 marbles each', Palette.ink),
      Twist.classic => (null, '', Palette.ink),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Palette.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: color == Palette.ink ? Palette.line : color.withValues(alpha: 0.6), width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: color == Palette.ink ? Palette.inkSoft : color),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(text, style: Styles.label)),
        ],
      ),
    );
  }
}

String colorName(int c) => const ['red', 'yellow', 'green', 'blue', 'purple', 'orange'][c % 6];

/// Easy · Medium · Hard for Unwind. A lock on Hard without Daily Sort+.
class LevelPicker extends StatelessWidget {
  final UnwindLevel level;
  final bool hardLocked;
  final ValueChanged<UnwindLevel> onChanged;
  const LevelPicker({super.key, required this.level, required this.hardLocked, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(UnwindLevel l) {
      final on = l == level;
      final locked = l == UnwindLevel.hard && hardLocked;
      return Semantics(
        button: true,
        selected: on,
        label: '${l.label}${locked ? ', Daily Sort+' : ''}',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : () => onChanged(l),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: on ? Palette.card : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.medium),
              boxShadow: on ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))] : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: on ? Palette.ink : Palette.inkSoft,
                  ),
                ),
                if (locked) ...[const SizedBox(width: 4), Icon(Icons.lock_rounded, size: 13, color: Palette.inkSoft)],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Palette.panel.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [for (final l in UnwindLevel.values) seg(l)]),
    );
  }
}
