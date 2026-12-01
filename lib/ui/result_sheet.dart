part of 'sheets.dart';

/// The sheet after a solve (or from Stats): stars, the painting and its
/// song, Next puzzle, sharing, friends and the stats.
class ResultSheet extends StatefulWidget {
  final GameController game;
  final Storage storage;
  final PremiumService premium;
  final bool showResult;
  final VoidCallback onPractice;

  /// Friends' results for this puzzle, and yours (null if not solved).
  final List<FriendResult> friends;
  final BoardEntry? me;
  final VoidCallback onFriends;
  final Future<void> Function() onShareToFriends;
  final VoidCallback onArchive;
  final VoidCallback onPlus;

  const ResultSheet({
    super.key,
    required this.game,
    required this.storage,
    required this.premium,
    required this.onPractice,
    required this.onFriends,
    required this.onShareToFriends,
    required this.onArchive,
    required this.onPlus,
    this.friends = const [],
    this.me,
    this.showResult = true,
  });

  @override
  State<ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends State<ResultSheet> {
  /// The solve's pours, worked out once (the painting, the song, the share
  /// card and the video all use them).
  late final _pours = widget.game.pours;

  @override
  void initState() {
    super.initState();
    // Paint the share image quietly once the stars, the painting and its
    // song are done (drawing it during them made a hitch), so tapping Share
    // usually opens the share screen at once.
    if (widget.showResult && widget.game.status == GameStatus.won) {
      Future<void>.delayed(const Duration(seconds: 8), () {
        if (mounted) _png ??= _render();
      });
    }
  }

  /// The 4:5 chat picture (Share) and the 9:16 story picture (Story).
  Future<Uint8List>? _png, _storyPng;

  Future<Uint8List> _render() => renderShareCard(_cardData());

  ShareCardData _cardData() {
    final g = widget.game;
    final p = g.puzzle;
    return ShareCardData(
      number: p.number,
      dayLabel: p.isPractice ? 'Unwind' : dayLabel(p.day),
      moves: g.movesUsed,
      par: p.par,
      stars: g.stars,
      streak: p.isPractice ? 0 : widget.storage.stats.currentStreak(p.number),
      pours: _pours,
      tubeCount: p.start.tubeCount,
      solved: [for (final t in g.board.tubes) List.of(t)],
      displayFont: GoogleFonts.fredoka(fontWeight: FontWeight.w700).fontFamily,
      bodyFont: GoogleFonts.nunito().fontFamily,
    );
  }

  /// Progress of the solve video while it's being made (null when idle).
  double? _clip;

  Future<void> _shareClip() async {
    if (_clip != null) return;
    final g = widget.game;
    final p = g.puzzle;
    if (!p.isPractice) await ensureName(context, widget.storage);
    if (!mounted) return;
    setState(() => _clip = 0);
    try {
      final path = await SolveClip.make(
        _cardData(),
        p.start,
        List.of(g.history),
        onProgress: (v) {
          if (mounted) setState(() => _clip = v);
        },
      );
      if (!mounted) return;
      if (path == null) {
        showToast(context, "Couldn't make the video this time", icon: Icons.videocam_off_rounded);
        return;
      }
      Analytics.send('Result.sharedVideo', {'puzzle': p.number});
      _toast(await shareVideo(path, _text()));
    } finally {
      if (mounted) setState(() => _clip = null);
    }
  }

  bool _sharing = false;

  String _text() {
    final g = widget.game;
    final stats = widget.storage.stats;
    final streak = g.archive ? 0 : stats.currentStreak(g.puzzle.number);
    final name = widget.storage.myName;
    return buildShareText(
      puzzle: g.puzzle,
      moves: g.movesUsed,
      stars: g.stars,
      attempts: g.attempts,
      moveColors: g.moveColors,
      streak: streak,
      hints: g.puzzle.isPractice ? 0 : widget.storage.hintsUsed(g.puzzle.number),
      plain: plainShareOn(context, widget.storage),
      link: g.puzzle.isPractice ? null : resultLink(myResult(g, widget.storage, name).encode()),
    );
  }

  Future<void> _shareImage({bool story = false}) async {
    if (_sharing) return;
    final g = widget.game;
    final p = g.puzzle;
    if (!p.isPractice) await ensureName(context, widget.storage);
    if (!mounted) return;
    setState(() => _sharing = true);
    try {
      final png = await (story
          ? (_storyPng ??= renderShareCard(_cardData(), format: ShareFormat.story))
          : (_png ??= _render()));
      Analytics.send(story ? 'Result.sharedStory' : 'Result.shared', {'puzzle': p.number});
      final name = 'daily-sort-${p.isPractice ? 'practice' : p.number}${story ? '-story' : ''}.png';
      final r = await shareImage(png, name, _text());
      _toast(r);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  bool _copied = false;

  Future<void> _copy() async {
    if (!widget.game.puzzle.isPractice) await ensureName(context, widget.storage);
    await Clipboard.setData(ClipboardData(text: _text()));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _toast(ShareOutcome r) {
    if (!mounted) return;
    if (r == ShareOutcome.copied) {
      showToast(context, 'Result copied. Paste it anywhere!', icon: Icons.content_copy_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final stats = widget.storage.stats;
    final solved = g.status == GameStatus.won;
    final showResult = widget.showResult && solved;
    final perfect = g.movesUsed <= g.puzzle.par;
    final perfectPct = stats.solved == 0 ? 0 : ((stats.stars[3] ?? 0) * 100 / stats.solved).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showResult) ...[
          SheetTitle(perfect ? 'Perfect sort!' : 'Sorted!'),
          const SizedBox(height: 8),
          _Stars(count: g.stars),
          const SizedBox(height: 8),
          Text(
            '${g.movesUsed} moves · par ${g.puzzle.par}${g.attempts > 1 ? ' · ${ordinal(g.attempts)} try' : ''}',
            textAlign: TextAlign.center,
            style: Styles.body.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 16),
          AspectRatio(
            aspectRatio: 1.6,
            child: Container(
              decoration: BoxDecoration(
                color: Palette.background,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: Palette.line, width: 2),
              ),
              clipBehavior: Clip.antiAlias,
              child: SolveArtPlayer(
                pours: _pours,
                tubeCount: g.puzzle.start.tubeCount,
                startDelay: const Duration(milliseconds: 1700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your solve, painted. Every solution makes a different picture and song.',
            textAlign: TextAlign.center,
            style: Styles.small,
          ),
          const SizedBox(height: 18),
          BigButton(label: 'Next puzzle', icon: Icons.arrow_forward_rounded, onTap: widget.onPractice),
          if (!g.puzzle.isPractice) ...[
            const SizedBox(height: 6),
            Text(
              'Today\'s daily is done. Unwind has endless calm puzzles.',
              textAlign: TextAlign.center,
              style: Styles.tiny,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SmallButton(
                  label: _sharing ? 'Painting…' : 'Share',
                  icon: Icons.ios_share_rounded,
                  onTap: _shareImage,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SmallButton(
                  label: _copied ? 'Copied!' : 'Copy emoji',
                  icon: _copied ? Icons.check_rounded : Icons.grid_view_rounded,
                  onTap: _copy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SmallButton(
                  label: 'Story',
                  icon: Icons.amp_stories_rounded,
                  onTap: () => _shareImage(story: true),
                ),
              ),
              if (SolveClip.supported) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SmallButton(
                    label: _clip == null ? 'Video' : 'Video ${(_clip! * 100).round()}%',
                    icon: Icons.movie_rounded,
                    onTap: _shareClip,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 22),
        ] else ...[
          const SheetTitle('Statistics'),
          const SizedBox(height: 18),
        ],
        if (g.puzzle.isPractice) ...[
          FreezeProgress(stats: stats, justEarned: g.earnedFreeze),
          const SizedBox(height: 12),
          Text(
            'Unwind puzzles solved: ${widget.storage.practiceSolved}',
            textAlign: TextAlign.center,
            style: Styles.noteStrong.copyWith(fontSize: 15),
          ),
        ] else
          _StatStrip([
            _Stat('${stats.solved}', 'Solved'),
            _Stat('${stats.currentStreak(g.puzzle.number)}', 'Streak'),
            _Stat('${stats.maxStreak}', 'Best'),
            _Stat('$perfectPct%', 'Perfect'),
          ]),
        if (!g.puzzle.isPractice) ...[
          const SizedBox(height: 22),
          HistoryCalendar(storage: widget.storage, today: puzzleNumberFor(DateTime.now())),
        ],
        if (!g.puzzle.isPractice && !g.archive) ...[
          const SizedBox(height: 22),
          _FriendsPreview(
            rows: rankDay(widget.friends, me: widget.me),
            onSeeAll: widget.onFriends,
            onShare: widget.onShareToFriends,
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SmallButton(label: 'My puzzles', icon: Icons.brush_rounded, onTap: widget.onArchive),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SmallButton(label: 'Friends', icon: Icons.people_alt_rounded, onTap: widget.onFriends),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (solved && !g.puzzle.isPractice && !g.archive) ...[
          Text('Next daily puzzle in', textAlign: TextAlign.center, style: Styles.note),
          const MidnightCountdown(),
          const SizedBox(height: 18),
        ],
        // A gentle note, only once the player has enjoyed a few dailies.
        if (!widget.premium.isPremium && widget.storage.stats.solved >= solvesBeforePlusNote)
          PlusBanner(text: 'Daily Sort+: every past puzzle, any time', onTap: widget.onPlus),
      ],
    );
  }
}

/// Top of today's friends board inside the result sheet.
class _FriendsPreview extends StatelessWidget {
  final List<BoardEntry> rows;
  final VoidCallback onSeeAll;
  final Future<void> Function() onShare;
  const _FriendsPreview({required this.rows, required this.onSeeAll, required this.onShare});

  @override
  Widget build(BuildContext context) {
    final friendsOnly = rows.where((r) => !r.isMe).isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Friends today', style: Palette.display(size: 20)),
            const Spacer(),
            if (!friendsOnly)
              TextButton(
                onPressed: onSeeAll,
                child: Text(
                  'See all',
                  style: TextStyle(fontWeight: FontWeight.w900, color: Palette.ink),
                ),
              ),
          ],
        ),
        if (friendsOnly)
          Squish(
            child: Material(
              color: Palette.background,
              borderRadius: BorderRadius.circular(Radii.card),
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.card),
                onTap: onShare,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const IconBadge(Icons.waving_hand_rounded, Hue.gold, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          rows.isEmpty
                              ? 'Invite friends to play. When they share their result, you\'ll see who sorted it in fewer moves.'
                              : 'Send your result to friends. When they share back, you\'ll see who sorted it in fewer moves.',
                          style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700, color: Palette.ink),
                        ),
                      ),
                      Icon(Icons.ios_share_rounded, color: Palette.ink),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          for (var i = 0; i < rows.length && i < 3; i++) BoardRow(rank: i + 1, e: rows[i]),
      ],
    );
  }
}

class _Stars extends StatefulWidget {
  final int count;
  const _Stars({required this.count});

  @override
  State<_Stars> createState() => _StarsState();
}

/// The star moment: each earned star flies in from above, one at a time,
/// with a rising note and a gold flash. Missing stars fade in quietly.
class _StarsState extends State<_Stars> with SingleTickerProviderStateMixin {
  static const _gap = 0.22; // of the animation, between stars
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  int _rung = 0;

  @override
  void initState() {
    super.initState();
    if (Motion.reduced) {
      _c.value = 1;
      return;
    }
    _c.addListener(() {
      // A note as each earned star lands.
      while (_rung < widget.count && _c.value >= 0.12 + _rung * _gap + 0.16) {
        Sounds.note(5 + _rung * 2, volume: 0.6);
        Haptics.land();
        _rung++;
      }
    });
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) =>
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) _star(i)]),
    );
  }

  Widget _star(int i) {
    final earned = i < widget.count;
    final start = 0.12 + i * _gap;
    final t = ((_c.value - start) / 0.3).clamp(0.0, 1.0);
    final Widget icon = Icon(Icons.star_rounded, size: 46, color: earned ? Palette.gold : Palette.line);
    if (!earned) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Opacity(opacity: t, child: icon),
      );
    }
    final fly = Curves.easeOutBack.transform(t);
    // A gold ring flashes out as the star lands.
    final flash = ((t - 0.5) / 0.5).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: 46,
        height: 46,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (flash > 0 && flash < 1)
              Container(
                width: 46 + 40 * flash,
                height: 46 + 40 * flash,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Palette.gold.withValues(alpha: 1 - flash),
                    width: 3 * (1 - flash) + 0.5,
                  ),
                ),
              ),
            Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, -60 * (1 - fly)),
                child: Transform.rotate(
                  angle: (1 - fly) * -1.2,
                  child: Transform.scale(scale: 0.4 + 0.6 * fly, child: icon),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Time left until the next daily, ticking each second. Its own widget so
/// that only these digits redraw, not the sheet around them.
class MidnightCountdown extends StatefulWidget {
  const MidnightCountdown({super.key});
  @override
  State<MidnightCountdown> createState() => _MidnightCountdownState();
}

class _MidnightCountdownState extends State<MidnightCountdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day + 1).difference(now);
    String two(int n) => n.toString().padLeft(2, '0');
    return Text(
      '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}',
      textAlign: TextAlign.center,
      style: Palette.display(size: 34).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}

/// The four headline numbers on one soft panel, split by hairlines.
class _StatStrip extends StatelessWidget {
  final List<Widget> stats;
  const _StatStrip(this.stats);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      color: Palette.panel,
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: Palette.line, width: 1.5),
    ),
    child: IntrinsicHeight(
      child: Row(
        children: [
          for (final (i, s) in stats.indexed) ...[
            if (i > 0) VerticalDivider(width: 1, thickness: 1, indent: 6, endIndent: 6, color: Palette.line),
            Expanded(child: s),
          ],
        ],
      ),
    ),
  );
}
