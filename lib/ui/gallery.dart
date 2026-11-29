import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/gallery.dart';
import '../services/storage.dart';
import 'palette.dart';
import 'sheets.dart';
import 'solve_art.dart';

/// Every daily you've solved, as its painting, newest first. A missed day
/// is an empty frame: past puzzles fill it in.
class GallerySheet extends StatefulWidget {
  final Gallery gallery;
  final Storage storage;
  final int today;

  /// Opens the past puzzles, to fill a gap.
  final VoidCallback onPastPuzzles;

  const GallerySheet({
    super.key,
    required this.gallery,
    required this.storage,
    required this.today,
    required this.onPastPuzzles,
  });

  @override
  State<GallerySheet> createState() => _GallerySheetState();
}

class _GallerySheetState extends State<GallerySheet> {
  final _paintings = <int, Painting>{};

  @override
  void initState() {
    super.initState();
    for (var n = widget.today; n >= 1; n--) {
      final p = widget.gallery.saved(n);
      if (p != null) _paintings[n] = p;
    }
    _paintMissing();
  }

  /// Older solves are painted again one at a time, newest first.
  Future<void> _paintMissing() async {
    for (var n = widget.today; n >= 1; n--) {
      if (_paintings.containsKey(n) || !widget.gallery.solved(n)) continue;
      try {
        final p = await widget.gallery.load(n);
        if (!mounted) return;
        if (p != null) setState(() => _paintings[n] = p);
      } catch (_) {}
    }
  }

  void _open(int n) {
    final p = _paintings[n];
    if (p == null) return;
    final r = widget.storage.day(n);
    showCozySheet<void>(context, PaintingSheet(painting: p, moves: r?.solvedMoves, par: r?.par));
  }

  @override
  Widget build(BuildContext context) {
    final solved = widget.gallery.count(widget.today);
    final missed = widget.today - solved - (widget.gallery.solved(widget.today) ? 0 : 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('My paintings'),
        const SizedBox(height: 6),
        Text(
          solved == 0
              ? 'Every daily you solve paints a picture. Your first one will hang here.'
              : '$solved ${solved == 1 ? 'painting' : 'paintings'}, one for every daily you solved.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
          children: [
            for (var n = widget.today; n >= 1; n--)
              _Frame(
                number: n,
                painting: _paintings[n],
                solved: widget.gallery.solved(n),
                isToday: n == widget.today,
                onTap: _paintings[n] != null
                    ? () => _open(n)
                    : (n == widget.today || widget.gallery.solved(n) ? null : widget.onPastPuzzles),
              ),
          ],
        ),
        if (missed > 0) ...[
          const SizedBox(height: 14),
          Text(
            'Missed a day? Tap its empty frame to play it from past puzzles.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.inkSoft),
          ),
        ],
      ],
    );
  }
}

class _Frame extends StatelessWidget {
  final int number;
  final Painting? painting;
  final bool solved, isToday;
  final VoidCallback? onTap;
  const _Frame({
    required this.number,
    required this.painting,
    required this.solved,
    required this.isToday,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final day = dayForNumber(number);
    final p = painting;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final label = '${weekdays[day.weekday - 1]} ${day.day}';
    final Widget inside;
    if (p != null) {
      inside = CustomPaint(
        painter: SolveArtPainter(pours: p.pours, tubeCount: p.tubeCount, showGuides: false),
      );
    } else if (solved) {
      // Being painted again from the saved moves.
      inside = Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: Palette.inkSoft),
        ),
      );
    } else {
      inside = Center(
        child: Text(
          isToday ? 'Today' : '+',
          style: TextStyle(fontSize: isToday ? 13 : 22, fontWeight: FontWeight.w900, color: Palette.inkSoft),
        ),
      );
    }
    return Semantics(
      button: onTap != null,
      label: '#$number, $label${p != null ? ', painting' : (isToday ? ', not solved yet' : ', missed')}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: p != null ? Palette.card : Palette.panel,
                    shape: BoxShape.circle,
                    border: Border.all(color: p != null ? Palette.gold : Palette.line, width: p != null ? 2 : 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: inside,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '#$number · $label',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// One painting, large, drawing itself again with its song.
class PaintingSheet extends StatelessWidget {
  final Painting painting;
  final int? moves, par;
  const PaintingSheet({super.key, required this.painting, this.moves, this.par});

  @override
  Widget build(BuildContext context) {
    final m = moves, p = par;
    final stars = m != null && p != null ? GameController.starsFor(m, p) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle('Daily #${painting.number}'),
        const SizedBox(height: 4),
        Text(
          [
            dayLabel(dayForNumber(painting.number)),
            if (m != null) '$m moves',
            if (stars != null) '⭐' * stars,
          ].join(' · '),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 14),
        AspectRatio(
          aspectRatio: 1.2,
          child: Container(
            decoration: BoxDecoration(
              color: Palette.background,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Palette.line, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: SolveArtPlayer(pours: painting.pours, tubeCount: painting.tubeCount),
          ),
        ),
        const SizedBox(height: 16),
        BigButton(label: 'Back to the gallery', onTap: () => Navigator.of(context).pop()),
      ],
    );
  }
}
