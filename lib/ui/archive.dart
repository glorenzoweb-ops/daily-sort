import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/gallery.dart';
import '../services/premium.dart';
import '../services/storage.dart';
import 'gallery.dart';
import 'palette.dart';
import 'sheets.dart';
import 'solve_art.dart';
import 'squish.dart';

/// My puzzles: every daily so far. A solved day shows its painting and
/// stars, and opens to the painting redrawing itself with its song. An
/// unsolved day is an empty frame to fill: the last few are free, the rest
/// is Daily Sort+.
class ArchiveSheet extends StatefulWidget {
  final int today;
  final Storage storage;
  final PremiumService premium;
  final Gallery gallery;
  final ValueChanged<int> onPick;
  final VoidCallback onUnlock;

  const ArchiveSheet({
    super.key,
    required this.today,
    required this.storage,
    required this.premium,
    required this.gallery,
    required this.onPick,
    required this.onUnlock,
  });

  @override
  State<ArchiveSheet> createState() => _ArchiveSheetState();
}

class _ArchiveSheetState extends State<ArchiveSheet> {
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

  /// Solves from before paintings were saved are painted again from their
  /// moves, one at a time, newest first.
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

  void _openPainting(int n) {
    final p = _paintings[n];
    if (p == null) return widget.onPick(n);
    final r = widget.storage.day(n);
    showCozySheet<void>(
      context,
      PaintingSheet(
        painting: p,
        moves: r?.solvedMoves,
        par: r?.par,
        onOpen: () {
          Navigator.of(context).pop();
          widget.onPick(n);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today, storage = widget.storage, premium = widget.premium;
    final solvedToday = storage.day(today)?.solved ?? false;
    // Today shows here once it's solved (before that it's on the main screen).
    final days = [if (solvedToday) today, for (var n = today - 1; n >= 1; n--) n];
    final past = [for (var n = today - 1; n >= 1; n--) n];
    final painted = days.where((n) => storage.day(n)?.solved ?? false).length;
    final toFill = past.where((n) => !(storage.day(n)?.solved ?? false)).length;
    // Puzzles you already played stay open: they're yours.
    bool isLocked(int n) => archiveLocked(n, today, premium) && storage.day(n) == null;
    final locked = past.where(isLocked).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('My puzzles'),
        const SizedBox(height: 6),
        Text(
          [
            '$painted ${painted == 1 ? 'painting' : 'paintings'}',
            if (toFill > 0) '$toFill ${toFill == 1 ? 'day' : 'days'} to fill',
          ].join(' · '),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.inkSoft),
        ),
        const SizedBox(height: 4),
        Text(
          'Every daily you solve paints a picture. Tap one to watch it again.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 14),
        if (days.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Palette.background, borderRadius: BorderRadius.circular(20)),
            child: Text(
              'Solve today\'s puzzle to hang your first painting. Every day\'s puzzle will wait for you here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w700, color: Palette.ink),
            ),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final n in days)
                _Tile(
                  number: n,
                  record: storage.day(n),
                  painting: _paintings[n],
                  locked: isLocked(n),
                  onTap: () => isLocked(n)
                      ? widget.onUnlock()
                      : ((storage.day(n)?.solved ?? false) ? _openPainting(n) : widget.onPick(n)),
                ),
            ],
          ),
        if (locked > 0 || (!premium.isPremium && past.isNotEmpty)) ...[
          const SizedBox(height: 16),
          PlusBanner(
            text: locked > 0
                ? 'Fill $locked more ${locked == 1 ? 'day' : 'days'} with Daily Sort+'
                : 'The last $freeArchiveDays days are free. Daily Sort+ keeps every puzzle forever.',
            onTap: widget.onUnlock,
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final int number;
  final DayRecord? record;
  final Painting? painting;
  final bool locked;
  final VoidCallback onTap;
  const _Tile({
    required this.number,
    required this.record,
    required this.painting,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final day = dayForNumber(number);
    final solved = record?.solved ?? false;
    final started = !solved && (record?.moves.isNotEmpty ?? false);
    final status = solved
        ? '✓ ${record!.solvedMoves} moves'
        : (started ? 'In progress' : (locked ? 'Daily Sort+' : 'Not played'));
    return Squish(
      child: Material(
        color: Palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: solved ? Palette.gold : Palette.line, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: locked ? 0.55 : 1,
                        child: _TileFace(day: day, record: record, painting: painting),
                      ),
                      if (locked)
                        Center(
                          child: CircleAvatar(
                            radius: 17,
                            backgroundColor: Palette.ink,
                            child: Icon(Icons.lock_rounded, size: 18, color: Palette.onInk),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('#$number', style: Palette.display(size: 16)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        dayLabel(day),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                      ),
                    ),
                  ],
                ),
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: solved ? const Color(0xFF1F9A7A) : Palette.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tappable gold "Daily Sort+" strip.
class PlusBanner extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const PlusBanner({super.key, required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) => Squish(
    child: Material(
      color: Palette.picked,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Text('✨', style: TextStyle(fontSize: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w800, color: Palette.ink),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Palette.ink),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The top of an archive tile: the weekday and how it went.
class _TileFace extends StatelessWidget {
  final DateTime day;
  final DayRecord? record;
  final Painting? painting;
  const _TileFace({required this.day, required this.record, this.painting});

  @override
  Widget build(BuildContext context) {
    final r = record;
    final solved = r?.solved ?? false;
    final par = r?.par, moves = r?.solvedMoves;
    final stars = !solved || par == null || moves == null ? 0 : GameController.starsFor(moves, par);
    final p = painting;
    return Container(
      decoration: BoxDecoration(
        color: solved ? Palette.picked : Palette.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (solved)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: p == null
                      // Being painted again from the saved moves.
                      ? Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Palette.inkSoft),
                          ),
                        )
                      : CustomPaint(
                          painter: SolveArtPainter(pours: p.pours, tubeCount: p.tubeCount, showGuides: false),
                        ),
                ),
              ),
            )
          else ...[
            // An empty frame, waiting to be filled.
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Palette.card,
                border: Border.all(color: Palette.line, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(weekdayShort[day.weekday - 1], style: Palette.display(size: 16, color: Palette.inkSoft)),
            ),
            const SizedBox(height: 6),
          ],
          if (solved && stars == 0)
            const Text(
              '✓',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1F9A7A)),
            )
          else if (solved)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: StarRow(count: stars, size: 15),
            ),
        ],
      ),
    );
  }
}

/// Three stars, the earned ones gold.
class StarRow extends StatelessWidget {
  final int count;
  final double size;
  const StarRow({super.key, required this.count, required this.size});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: size, color: i < count ? Palette.gold : Palette.line),
    ],
  );
}
