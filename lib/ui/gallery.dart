import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/gallery.dart';
import 'palette.dart';
import 'sheets.dart';
import 'solve_art.dart';

/// One painting, large, drawing itself again with its song.
class PaintingSheet extends StatelessWidget {
  final Painting painting;
  final int? moves, par;

  /// Opens the puzzle itself (its finished board).
  final VoidCallback? onOpen;
  const PaintingSheet({super.key, required this.painting, this.moves, this.par, this.onOpen});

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
        BigButton(label: 'Back to my puzzles', onTap: () => Navigator.of(context).pop()),
        if (onOpen != null) ...[
          const SizedBox(height: 8),
          SmallButton(label: 'See the board', icon: Icons.grid_view_rounded, onTap: onOpen!),
        ],
      ],
    );
  }
}
