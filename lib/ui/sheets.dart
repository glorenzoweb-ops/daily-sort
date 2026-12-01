import 'dart:async';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/analytics.dart';
import '../services/clip.dart';
import '../services/feedback.dart';
import '../services/friends.dart';
import '../services/premium.dart';
import '../services/share.dart';
import '../services/sound.dart';
import '../services/storage.dart';
import 'ambient_clock.dart';
import 'archive.dart';
import 'history.dart';
import 'motion.dart';
import 'palette.dart';
import 'share_cards.dart';
import 'social.dart';
import 'solve_art.dart';
import 'squish.dart';
import 'streak.dart';
import 'styles.dart';
import 'toast.dart';

part 'result_sheet.dart';

Future<T?> showCozySheet<T>(BuildContext context, Widget child) {
  // The board behind the sheet stops its idle animation while it's covered.
  AmbientClock.instance.hold();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // Dragging is handled by _DragToClose, from anywhere on the sheet.
    enableDrag: false,
    // Tall sheets (settings) stop below the status bar, notch and Dynamic Island.
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // A clear scrim (like iOS sheets) so what's behind reads as background.
    barrierColor: Palette.dark ? const Color(0x99000000) : const Color(0x701E1A33),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      reverseDuration: Duration(milliseconds: 240),
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (_) => Align(
      alignment: Alignment.bottomCenter,
      child: _DragToClose(
        builder: (scroll) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Palette.card, Palette.cardLow],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              boxShadow: const [BoxShadow(color: Color(0x33241A10), blurRadius: 30, offset: Offset(0, -6))],
            ),
            padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + MediaQuery.paddingOf(context).bottom),
            child: SingleChildScrollView(
              controller: scroll,
              physics: const ClampingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(color: Palette.line, borderRadius: BorderRadius.circular(3)),
                  ),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  ).whenComplete(AmbientClock.instance.release);
}

/// Lets a sheet be pulled down from anywhere on it, not only the handle:
/// a downward drag while its content is scrolled to the top moves the whole
/// sheet, and a long or quick enough pull closes it. Sideways drags (the
/// volume sliders) and scrolling the content still work as before.
class _DragToClose extends StatefulWidget {
  final Widget Function(ScrollController scroll) builder;
  const _DragToClose({required this.builder});

  @override
  State<_DragToClose> createState() => _DragToCloseState();
}

class _DragToCloseState extends State<_DragToClose> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _offset = _from * (1 - Curves.easeOutCubic.transform(_back.value))));

  double _offset = 0, _from = 0;
  Offset? _down;
  bool? _vertical; // decided once the finger has moved a little
  bool _pulling = false;
  final List<(int, double)> _recent = []; // (time µs, y) for the release speed

  @override
  void dispose() {
    _scroll.dispose();
    _back.dispose();
    super.dispose();
  }

  bool get _atTop => !_scroll.hasClients || _scroll.offset <= 0;

  void _onDown(PointerDownEvent e) {
    if (_down != null) return; // a second finger: ignore it
    _back.stop();
    _down = e.position;
    _vertical = null;
    _pulling = false;
    _recent.clear();
  }

  void _onMove(PointerMoveEvent e) {
    final d = _down;
    if (d == null) return;
    final moved = e.position - d;
    if (_vertical == null && moved.distance > 8) _vertical = moved.dy.abs() > moved.dx.abs() * 1.4;
    if (_vertical != true) return;
    _recent.add((e.timeStamp.inMicroseconds, e.position.dy));
    if (_recent.length > 6) _recent.removeAt(0);
    if (!_pulling) {
      // Start pulling the sheet once the content can't scroll up any more.
      if (e.delta.dy > 0 && _atTop) _pulling = true;
      return;
    }
    setState(() => _offset = (_offset + e.delta.dy).clamp(0.0, double.infinity));
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
  }

  void _onUp(PointerEvent e) {
    if (_down == null) return;
    _down = null;
    if (!_pulling) return;
    _pulling = false;
    var speed = 0.0; // px per second, downward
    if (_recent.length >= 2) {
      final (t0, y0) = _recent.first;
      final (t1, y1) = _recent.last;
      if (t1 > t0) speed = (y1 - y0) / ((t1 - t0) / 1e6);
    }
    final height = context.size?.height ?? 400;
    if (_offset > height * 0.3 || (speed > 700 && _offset > 20)) {
      Navigator.of(context).maybePop();
    } else if (_offset > 0) {
      _from = _offset;
      _back.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onUp,
      child: Transform.translate(offset: Offset(0, _offset), child: widget.builder(_scroll)),
    );
  }
}

class SheetTitle extends StatelessWidget {
  final String text;
  const SheetTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text, textAlign: TextAlign.center, style: Palette.display());
}

// ---------------------------------------------------------------------------
// How to play

class HowToSheet extends StatelessWidget {
  const HowToSheet({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(IconData glyph, Hue tint, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(glyph, tint, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 16, height: 1.35, color: Palette.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('How to play'),
        const SizedBox(height: 16),
        row(
          Icons.touch_app_rounded,
          Hue.blue,
          'Tap a tube to pick up its top marble, then tap another tube to pour it in.',
        ),
        row(Icons.water_drop_rounded, Hue.pink, 'You can only pour onto the same color, or into an empty tube.'),
        row(Icons.science_rounded, Hue.purple, 'Sort every color into its own tube before you run out of moves.'),
        row(Icons.star_rounded, Hue.gold, 'Par is the fewest moves possible. Hit par for three stars.'),
        row(
          Icons.verified_rounded,
          Hue.green,
          'A solver checks every puzzle before it reaches you, so par is always possible.',
        ),
        row(Icons.public_rounded, Hue.blue, 'Everyone in the world gets the same puzzle. A new one drops at midnight.'),
        row(Icons.auto_awesome_rounded, Hue.coral, 'Some days add a twist: a picky tube, a locked tube or tall tubes.'),
        row(
          Icons.music_note_rounded,
          Hue.purple,
          'Every pour plays a note. Your solve becomes a song and a painting to share.',
        ),
        row(Icons.spa_rounded, Hue.green, 'Want more? Unwind has endless calm puzzles with no move limit.'),
        const SizedBox(height: 20),
        BigButton(label: "Let's sort", onTap: () => Navigator.pop(context)),
      ],
    );
  }
}

/// A small outlined button with an icon (Share, Copy emoji).
class SmallButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const SmallButton({super.key, required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Squish(
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.ink,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: Palette.tubeStroke, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: Palette.body(size: 14, weight: FontWeight.w800),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

class _Stat extends StatelessWidget {
  final String value, label;
  const _Stat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: Palette.display(size: 28)),
      Text(label, style: Styles.small),
    ],
  );
}

class BigButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  const BigButton({super.key, required this.label, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    return Squish(
      child: SizedBox(
        height: 56,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Palette.ink,
            foregroundColor: Palette.onInk,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            textStyle: Palette.body(size: 18, weight: FontWeight.w800),
          ),
          onPressed: onTap,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 10)],
                Text(label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Day label like "Fri, Nov 20".
String dayLabel(DateTime d) {
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${weekdayShort[d.weekday - 1]}, ${mo[d.month - 1]} ${d.day}';
}

/// "Tuesday, December 1".
String dayLabelLong(DateTime d) {
  const mo = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${weekdayLong[d.weekday - 1]}, ${mo[d.month - 1]} ${d.day}';
}

String difficultyLabel(Difficulty d) => switch (d) {
  Difficulty.easy => 'Easy',
  Difficulty.medium => 'Medium',
  Difficulty.hard => 'Tricky',
};
