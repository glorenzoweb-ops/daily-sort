import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/storage.dart';
import 'advent.dart' show adventSeason;
import 'archive.dart' show StarRow;
import 'game_widgets.dart' show TwistChip;
import 'motion.dart';
import 'palette.dart';
import 'perf.dart';
import 'sheets.dart';
import 'squish.dart';
import 'streak.dart';
import 'styles.dart';

/// The calm first screen: a greeting, today's puzzle and one big button.
/// The sky behind it is the game's own, so it follows the hour.
class HomeView extends StatefulWidget {
  final Storage storage;

  /// Today's game, once loaded.
  final GameController? daily;
  final VoidCallback onPlay;
  final VoidCallback onUnwind;
  final VoidCallback onArchive;
  final VoidCallback onExtras;
  final VoidCallback onStats;
  final VoidCallback onSettings;
  final VoidCallback onHowTo;
  final VoidCallback onStreak;

  /// Opens the advent calendar; shown only in its season.
  final VoidCallback? onAdvent;
  final DateTime? now;
  const HomeView({
    super.key,
    required this.storage,
    required this.daily,
    required this.onPlay,
    required this.onUnwind,
    required this.onArchive,
    required this.onExtras,
    required this.onStats,
    required this.onSettings,
    required this.onHowTo,
    required this.onStreak,
    this.onAdvent,
    this.now,
  });

  @override
  State<HomeView> createState() => _HomeViewState();
}

/// "Good evening, Gio": by the hour, with the player's name if known. The
/// sky behind already shows the sun or moon, so it needs no emoji.
String greeting(DateTime now, String name) {
  final h = now.hour;
  final hello = h < 5
      ? 'Good night'
      : h < 12
      ? 'Good morning'
      : h < 18
      ? 'Good afternoon'
      : h < 22
      ? 'Good evening'
      : 'Good night';
  final n = name.trim();
  return n.isEmpty ? hello : '$hello, $n';
}

class _HomeViewState extends State<HomeView> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Keeps the countdown to the next puzzle fresh.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final d = widget.daily;
    final stats = widget.storage.stats;
    final today = d?.puzzle.number ?? puzzleNumberFor(now);
    final soft = Styles.body;
    return LayoutBuilder(
      builder: (context, box) {
        // Short phones (iPhone SE): tighter gaps, so everything down to the
        // bottom icons fits without scrolling.
        final compact = box.maxHeight < 700;
        // The bottom bar is pinned; only the content above it scrolls (when
        // a short phone needs it), centered in the space that's left.
        return Padding(
          padding: EdgeInsets.fromLTRB(20, compact ? 8 : 16, 20, compact ? 4 : 8),
          child: Column(
            children: [
              Expanded(
                // If a short phone has to scroll, the content fades out
                // before the bar instead of being cut by it.
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                    stops: [0, 0.96, 1],
                  ).createShader(r),
                  child: LayoutBuilder(
                    builder: (context, inner) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: inner.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              greeting(now, widget.storage.myName),
                              textAlign: TextAlign.center,
                              style: soft.copyWith(fontSize: 17),
                            ),
                            const SizedBox(height: 10),
                            const SecretTaps(child: DroppingLogo()),
                            SizedBox(height: compact ? 8 : 26),
                            _TodayCard(game: d, storage: widget.storage, now: now, onPlay: widget.onPlay),
                            SizedBox(height: compact ? 10 : 18),
                            // A brand-new player sees just Play; the flame shows up
                            // with their first solve.
                            if (stats.maxStreak > 0 || stats.freezes > 0)
                              StreakFlame(
                                streak: stats.currentStreak(today),
                                litToday: stats.lastSolvedNumber >= today,
                                freezes: stats.freezes,
                                onTap: widget.onStreak,
                              ),
                            const SizedBox(height: 10),
                            WeekDots(storage: widget.storage, today: today, now: now),
                            SizedBox(height: compact ? 10 : 22),
                            _DoorCard.unwind(
                              solved: widget.storage.practiceSolved,
                              compact: compact,
                              onTap: widget.onUnwind,
                            ),
                            if (widget.onAdvent case final open? when adventSeason(now)) ...[
                              SizedBox(height: compact ? 8 : 10),
                              _DoorCard.advent(compact: compact, onTap: open),
                            ],
                            if (_yesterday(widget.storage, today) case final y?) ...[
                              const SizedBox(height: 14),
                              Text(y, textAlign: TextAlign.center, style: soft.copyWith(fontSize: 14)),
                            ],
                            SizedBox(height: compact ? 8 : 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: compact ? 6 : 10),
              _BottomIcons(
                compact: compact,
                items: [
                  (Icons.brush_rounded, 'My puzzles', widget.onArchive),
                  (Icons.palette_rounded, 'Extras', widget.onExtras),
                  (Icons.bar_chart_rounded, 'Stats', widget.onStats),
                  (Icons.help_outline_rounded, 'How to', widget.onHowTo),
                  (Icons.tune_rounded, 'Settings', widget.onSettings),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Today's puzzle and the one big button: Play, Continue or See my result.
class _TodayCard extends StatelessWidget {
  final GameController? game;
  final Storage storage;
  final DateTime now;
  final VoidCallback onPlay;
  const _TodayCard({required this.game, required this.storage, required this.now, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final g = game;
    final soft = Styles.body;
    final String label;
    final String status;
    if (g == null) {
      label = 'One moment…';
      status = 'Getting today\'s puzzle ready';
    } else if (g.status == GameStatus.won) {
      label = 'See my result';
      final left = DateTime(now.year, now.month, now.day + 1).difference(now);
      status = 'Solved in ${g.movesUsed} moves · next puzzle in ${left.inHours} h ${left.inMinutes % 60} min';
    } else if (g.movesUsed > 0) {
      label = 'Continue';
      status = '${g.movesUsed} ${g.movesUsed == 1 ? 'move' : 'moves'} in · pick up where you left off';
    } else {
      label = 'Play';
      status = 'Same puzzle for everyone today';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: Palette.card.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Palette.line, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x22241A10), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(
        children: [
          Text(
            g == null ? 'TODAY' : 'DAILY #${g.puzzle.number}  ·  ${difficultyLabel(g.puzzle.difficulty).toUpperCase()}',
            textAlign: TextAlign.center,
            style: Styles.tiny.copyWith(fontWeight: FontWeight.w900, letterSpacing: 1.4),
          ),
          const SizedBox(height: 2),
          Text(
            g == null ? 'One moment' : dayLabelLong(g.puzzle.day),
            textAlign: TextAlign.center,
            style: Palette.display(size: 26),
          ),
          if (g != null && g.puzzle.twist != Twist.classic) ...[
            const SizedBox(height: 10),
            TwistChip(puzzle: g.puzzle),
          ],
          if (g?.status == GameStatus.won) ...[const SizedBox(height: 10), StarRow(count: g!.stars, size: 22)],
          const SizedBox(height: 10),
          Text(status, textAlign: TextAlign.center, style: soft),
          const SizedBox(height: 12),
          BigButton(
            label: label,
            icon: g?.status == GameStatus.won ? Icons.auto_awesome_rounded : Icons.play_arrow_rounded,
            onTap: g == null ? () {} : onPlay,
          ),
        ],
      ),
    );
  }
}

/// This week, Monday to Sunday: a gold dot for each solved daily, a ring
/// around today.
class WeekDots extends StatelessWidget {
  final Storage storage;
  final int today;
  final DateTime now;
  const WeekDots({super.key, required this.storage, required this.today, required this.now});

  @override
  Widget build(BuildContext context) {
    final weekday = now.weekday; // 1 = Monday
    // On a soft surface of its own, so the sky's snow and stars pass behind
    // the letters instead of between them.
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
        decoration: BoxDecoration(
          color: Palette.card.withValues(alpha: Palette.dark ? 0.55 : 0.6),
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 7; i++)
              Builder(
                builder: (_) {
                  final n = today - (weekday - 1) + i;
                  final isToday = i == weekday - 1;
                  final future = i > weekday - 1;
                  final solved = !future && n >= 1 && (storage.day(n)?.solved ?? false);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Semantics(
                      label:
                          '${weekdayLong[i]}'
                          '${solved ? ', solved' : (future ? '' : ', not solved')}',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          Text(
                            weekdayLetter[i],
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isToday ? Palette.ink : Palette.inkSoft,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: solved ? Palette.gold : (future ? Colors.transparent : Palette.card),
                              border: Border.all(
                                color: isToday ? Palette.ink : Palette.inkSoft.withValues(alpha: future ? 0.5 : 0.8),
                                width: isToday ? 2.5 : 1.5,
                              ),
                            ),
                            child: solved
                                ? const Icon(Icons.check_rounded, size: 14, color: Palette.navy)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _BottomIcons extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> items;
  final bool compact;
  const _BottomIcons({required this.items, this.compact = false});

  @override
  Widget build(BuildContext context) => Container(
    // A soft floating bar, so the icons sit on a surface of their own
    // instead of straight on the hills.
    margin: EdgeInsets.fromLTRB(4, 0, 4, compact ? 4 : 10),
    padding: EdgeInsets.symmetric(vertical: compact ? 2 : 4),
    decoration: BoxDecoration(
      color: Palette.card.withValues(alpha: Palette.dark ? 0.72 : 0.78),
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: Palette.line),
      boxShadow: const [BoxShadow(color: Color(0x14241A10), blurRadius: 16, offset: Offset(0, 4))],
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final (icon, label, onTap) in items)
          Expanded(
            child: Squish(
              pressedScale: 0.85,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.medium),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 26, color: Palette.ink),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.inkSoft),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// "DAILY SORT": each letter drops in as a colored ball, bounces, and turns
/// into its letter. Under a second, once per launch; a tap skips it.
class DroppingLogo extends StatefulWidget {
  const DroppingLogo({super.key});

  /// Played already this launch: later visits show the logo at once.
  static bool played = false;

  @override
  State<DroppingLogo> createState() => _DroppingLogoState();
}

class _DroppingLogoState extends State<DroppingLogo> with SingleTickerProviderStateMixin {
  static const _text = 'DAILY SORT';
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));

  @override
  void initState() {
    super.initState();
    if (DroppingLogo.played || Motion.reduced) {
      _c.value = 1;
    } else {
      DroppingLogo.played = true;
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Palette.display(size: 44, spacing: 2).copyWith(
      shadows: const [
        Shadow(color: Color(0xFFFFC23F), offset: Offset(0, 3)),
        Shadow(color: Color(0x33000000), offset: Offset(0, 5), blurRadius: 6),
      ],
    );
    return GestureDetector(
      onTap: () => _c.value = 1,
      child: Semantics(
        header: true,
        label: 'Daily Sort',
        excludeSemantics: true,
        // Big text sizes shrink the logo to fit instead of spilling over.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < _text.length; i++) _text[i] == ' ' ? const SizedBox(width: 14) : _letter(i, style),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _letter(int i, TextStyle style) {
    const step = 0.045, span = 0.5;
    final t = ((_c.value - i * step) / span).clamp(0.0, 1.0);
    final fall = Curves.bounceOut.transform((t / 0.7).clamp(0.0, 1.0));
    final morph = ((t - 0.6) / 0.4).clamp(0.0, 1.0);
    final color = Palette.balls[i % Palette.balls.length];
    return Transform.translate(
      offset: Offset(0, -70 * (1 - fall)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(
            opacity: morph,
            child: Text(_text[i], style: style),
          ),
          if (morph < 1 && t > 0)
            Opacity(
              opacity: 1 - morph,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.4),
                    colors: [Color.lerp(color, Colors.white, 0.55)!, color, Color.lerp(color, Colors.black, 0.25)!],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// How yesterday's puzzle went, or null when it wasn't played.
String? _yesterday(Storage storage, int today) {
  final r = storage.day(today - 1);
  if (r == null) return null;
  final moves = r.solvedMoves;
  if (r.solved && moves != null) {
    final par = r.par;
    final stars = par == null ? '' : ' ${'⭐' * GameController.starsFor(moves, par)}';
    return 'Yesterday: sorted in $moves$stars';
  }
  return r.moves.isEmpty ? null : 'Yesterday\'s puzzle is still open in the archive';
}

/// A soft card that leads somewhere (Unwind, the advent calendar).
class _DoorCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Less padding, for short phones.
  final bool compact;
  const _DoorCard({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.compact = false,
  });

  /// The way into Unwind, with how many calm puzzles are behind you.
  factory _DoorCard.unwind({required int solved, required VoidCallback onTap, bool compact = false}) => _DoorCard(
    icon: Icons.spa_rounded,
    iconColor: const Color(0xFF2E9E78),
    iconBackground: Palette.dark ? const Color(0xFF1C3A31) : const Color(0xFFDDF2E8),
    title: 'Unwind',
    subtitle: solved > 0
        ? 'Endless calm puzzles · $solved solved'
        : compact
        ? 'Endless calm puzzles'
        : 'Endless calm puzzles, no move limit',
    onTap: onTap,
    compact: compact,
  );

  /// The advent calendar, in its season.
  factory _DoorCard.advent({required VoidCallback onTap, bool compact = false}) => _DoorCard(
    icon: Icons.park_rounded,
    iconColor: const Color(0xFFC8553D),
    iconBackground: Palette.dark ? const Color(0xFF3A2320) : const Color(0xFFFBE3DC),
    title: 'Advent calendar',
    subtitle: 'A cozy puzzle a day, Dec 1 to 24',
    onTap: onTap,
    compact: compact,
  );

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Squish(
        child: Material(
          color: Palette.card.withValues(alpha: 0.85),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card),
            side: BorderSide(color: Palette.line, width: 1.5),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, compact ? 10 : 14, 12, compact ? 10 : 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: iconBackground, shape: BoxShape.circle),
                    child: Icon(icon, color: iconColor),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: Palette.display(size: 20)),
                        Text(subtitle, style: Styles.note),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Palette.inkSoft),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
