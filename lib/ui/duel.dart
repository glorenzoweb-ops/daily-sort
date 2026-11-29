import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/board.dart';
import '../game/daily.dart';
import '../game/game_controller.dart';
import 'palette.dart';
import 'sheets.dart';
import 'social.dart';

/// The boards a path goes through, from the start. Stops at the first move
/// that doesn't fit (a damaged link), so a bad path can't break the replay.
List<BoardState> replayBoards(BoardState start, List<Move> path) {
  final out = [start];
  var b = start;
  for (final m in path) {
    final n = b.tubes.length;
    if (m.from < 0 || m.to < 0 || m.from >= n || m.to >= n || !b.canPour(m.from, m.to)) break;
    b = b.apply(m);
    out.add(b);
  }
  return out;
}

/// You and a friend, side by side: both solves of today's puzzle replayed
/// move by move at the same pace, and who came closer to par.
class DuelSheet extends StatefulWidget {
  final DailyPuzzle puzzle;
  final String myName, friendName;
  final List<Move> myPath, friendPath;
  const DuelSheet({
    super.key,
    required this.puzzle,
    required this.myName,
    required this.friendName,
    required this.myPath,
    required this.friendPath,
  });

  @override
  State<DuelSheet> createState() => _DuelSheetState();
}

class _DuelSheetState extends State<DuelSheet> {
  late final _mine = replayBoards(widget.puzzle.start, widget.myPath);
  late final _theirs = replayBoards(widget.puzzle.start, widget.friendPath);
  int _step = 0;
  Timer? _timer;

  int get _last => (_mine.length > _theirs.length ? _mine.length : _theirs.length) - 1;

  @override
  void initState() {
    super.initState();
    _play();
  }

  void _play() {
    _timer?.cancel();
    setState(() => _step = 0);
    _timer = Timer.periodic(const Duration(milliseconds: 550), (t) {
      if (!mounted) return t.cancel();
      if (_step >= _last) return t.cancel();
      setState(() => _step++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final par = widget.puzzle.par;
    final me = widget.myPath.length, them = widget.friendPath.length;
    final verdict = me == them
        ? 'A tie! You both took $me moves.'
        : (me < them
              ? 'You win by ${them - me} ${them - me == 1 ? 'move' : 'moves'}!'
              : '${widget.friendName} wins by ${me - them} ${me - them == 1 ? 'move' : 'moves'}.');
    final playing = _timer?.isActive ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle('You vs ${widget.friendName}'),
        const SizedBox(height: 4),
        Text(
          'Today\'s puzzle #${widget.puzzle.number} · par $par',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Side(
                name: 'You',
                avatar: widget.myName.isEmpty ? 'Me' : widget.myName,
                boards: _mine,
                step: _step,
                par: par,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Side(name: widget.friendName, avatar: widget.friendName, boards: _theirs, step: _step, par: par),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(verdict, textAlign: TextAlign.center, style: Palette.display(size: 22)),
        const SizedBox(height: 14),
        BigButton(
          label: playing ? 'Playing…' : 'Watch again',
          icon: Icons.replay_rounded,
          onTap: playing ? () {} : _play,
        ),
      ],
    );
  }
}

class _Side extends StatelessWidget {
  final String name, avatar;
  final List<BoardState> boards;
  final int step, par;
  const _Side({required this.name, required this.avatar, required this.boards, required this.step, required this.par});

  @override
  Widget build(BuildContext context) {
    final total = boards.length - 1;
    final at = step < total ? step : total;
    final done = step >= total;
    final stars = GameController.starsFor(total, par);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(
        color: done ? Palette.picked : Palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: done ? Palette.gold : Palette.line, width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Avatar(avatar, size: 26),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Palette.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AspectRatio(aspectRatio: 1.25, child: CustomPaint(painter: MiniBoardPainter(boards[at]))),
          const SizedBox(height: 8),
          Text(
            done ? '$total moves ${'⭐' * stars}' : 'move $at',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.ink),
          ),
        ],
      ),
    );
  }
}

/// A small, flat drawing of a board: tubes and colored balls.
class MiniBoardPainter extends CustomPainter {
  final BoardState board;
  MiniBoardPainter(this.board);

  @override
  void paint(Canvas canvas, Size size) {
    final n = board.tubes.length;
    final cap = board.capacity;
    final w = size.width / (n + (n - 1) * 0.3);
    final ball = w * 0.82;
    final h = ball * cap + w * 0.35;
    final top = (size.height - h) / 2;
    final glass = Paint()..color = Palette.line;
    final rim = Paint()
      ..color = Palette.tubeStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < n; i++) {
      final x = i * w * 1.3;
      final r = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, top, w, h),
        bottomLeft: Radius.circular(w / 2),
        bottomRight: Radius.circular(w / 2),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(r, glass);
      canvas.drawRRect(r, rim);
      final t = board.tubes[i];
      for (var k = 0; k < t.length; k++) {
        final c = Offset(x + w / 2, top + h - w * 0.12 - ball / 2 - k * ball);
        canvas.drawCircle(c, ball * 0.44, Paint()..color = Palette.balls[t[k] % Palette.balls.length]);
      }
    }
  }

  @override
  bool shouldRepaint(MiniBoardPainter old) => !identical(old.board, board);
}
