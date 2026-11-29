import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/analytics.dart';
import '../services/background.dart';
import '../services/cloud_sync.dart';
import '../services/premium.dart';
import '../services/storage.dart';
import 'board_view.dart';
import 'confetti.dart';
import 'home.dart';
import 'motion.dart';
import 'perf.dart';
import 'palette.dart';
import 'sky.dart';
import '../services/friends.dart';
import '../services/gallery.dart';
import '../services/league.dart';
import '../services/link.dart';
import '../services/puzzles.dart';
import '../services/reactions.dart';
import '../services/reminders.dart';
import '../services/share.dart';
import 'advent.dart';
import 'appearance.dart';
import 'archive.dart';
import 'sheets.dart';
import 'shop.dart';
import 'social.dart';
import 'perf_log.dart';
import 'streak.dart';
import 'tutorial.dart';
import 'gallery.dart';
import 'game_widgets.dart';
import 'settings_sheet.dart';
import 'warmup.dart';
import 'toast.dart';

class GameScreen extends StatefulWidget {
  final Storage storage;
  final PremiumService premium;
  final Appearance appearance;

  /// A friend's result from the link that opened the app (`?r=...`).
  final String? incomingResult;

  /// A backup code was restored: the app starts over with its data.
  final VoidCallback? onRestored;
  const GameScreen({
    super.key,
    required this.storage,
    required this.premium,
    required this.appearance,
    this.incomingResult,
    this.onRestored,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  // Both modes stay alive, so switching never loses your place.
  GameController? _daily, _unwind;

  /// A past puzzle opened from the archive. It sits in the Daily slot until
  /// you go back to today.
  GameController? _archive;
  bool _inUnwind = false;

  /// The opening menu shows first; Play (or any way into a puzzle) leaves it.
  /// A friend's result link goes straight to the board.
  late bool _home = widget.incomingResult == null;

  /// The guided first puzzle is on screen.
  bool _tutorial = false;

  void _tutorialDone() {
    widget.storage.setSeenHowTo();
    setState(() => _tutorial = false);
  }

  void _leaveHome() {
    if (_home) setState(() => _home = false);
  }

  void _goHome() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    setState(() => _home = true);
  }

  /// Play from the menu: today's board (or its result, once solved). The very
  /// first time, how to play comes first.
  Future<void> _playFromHome() async {
    final d = _daily;
    if (d == null) return;
    setState(() {
      _home = false;
      _inUnwind = false;
      _archive?.dispose();
      _archive = null;
    });
    if (!widget.storage.seenHowTo) {
      // First time: the guided puzzle teaches the rules by playing.
      setState(() => _tutorial = true);
    } else if (d.status == GameStatus.won) {
      unawaited(_openResults());
    }
  }

  late final Puzzles _puzzles = Puzzles(widget.storage);
  late final Friends _friends = Friends(widget.storage);
  late final Reactions _reactions = Reactions(widget.storage);
  late final Groups _groups = Groups(widget.storage);
  late final League _league = League(widget.storage, _friends, _puzzles);
  Reaction? _incomingReaction;
  final _confetti = ConfettiController();
  GameController? get _game => _inUnwind ? _unwind : (_archive ?? _daily);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDaily();
    // Compile the graphics effects once the first screen is up, before the
    // first tube completes.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future<void>.delayed(const Duration(milliseconds: 300), warmUpEffects),
    );
    // Then the emoji font and every text weight, before the first menu opens.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future<void>.delayed(const Duration(milliseconds: 700), warmUpText),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _daily?.dispose();
    _unwind?.dispose();
    _archive?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A new day started while the app was in the background.
    if (state == AppLifecycleState.resumed &&
        _daily != null &&
        puzzleNumberFor(DateTime.now()) != _daily!.puzzle.number) {
      _loadDaily();
    }
  }

  Future<void> _loadDaily() async {
    final puzzle = await _puzzles.daily(DateTime.now());
    if (!mounted) return;
    // Missed a day? A trip across time zones is forgiven, and banked streak
    // freezes cover the rest.
    final stats = widget.storage.stats;
    final travel = stats.applyTravelGrace(puzzle.number, DateTime.now().timeZoneOffset.inMinutes);
    final used = stats.applyFreezes(puzzle.number);
    final lost = used == 0 && stats.streak == 0 && widget.storage.stats.streak > 0;
    if (travel || used > 0 || lost) await widget.storage.saveStats(stats);
    if (used > 0) {
      _toastFreezeUsed(used, stats.streak);
    } else if (travel) {
      _toastTravel(stats.streak);
    }
    setState(() {
      _daily?.dispose();
      _daily = GameController(puzzle, widget.storage);
    });
    // Get an Unwind puzzle ready while the player looks at today's board.
    Future<void>.delayed(const Duration(milliseconds: 1500), _puzzles.prefetchUnwind);
    final fromFriend = await _takeIncoming(puzzle.number);
    if (!widget.storage.seenHowTo && !_home) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      unawaited(widget.storage.setSeenHowTo());
      await showCozySheet(context, const HowToSheet());
    }
    final joined = _joinedToast;
    if (joined != null) {
      _joinedToast = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(context, joined, icon: Icons.groups_rounded, duration: const Duration(seconds: 6));
      });
    } else if (fromFriend != null) {
      _toastFriend(fromFriend, puzzle.number);
    }
    final x = _incomingReaction;
    if (x != null) {
      _incomingReaction = null;
      _toastReaction(x);
    }
  }

  bool _tookIncoming = false;

  /// "You joined Family", shown once the screen is up.
  String? _joinedToast;

  /// Saves the friend's result from the link that opened the app.
  Future<FriendResult?> _takeIncoming(int today) async {
    if (_tookIncoming) return null;
    _tookIncoming = true;
    final r = FriendResult.decode(widget.incomingResult);
    final x = Reaction.decode(incomingReactionParam());
    final join = incomingJoinParam();
    clearIncomingParam();
    if (x != null && x.number <= today && await _reactions.receive(x, today: today)) _incomingReaction = x;
    if (join != null) {
      final said = await _takeLink(null, join);
      if (said != null) _joinedToast = said;
    }
    if (r == null || r.number > today) return null;
    await _groups.noteResult(r);
    final added = await _friends.add(r, today: today);
    return added ? r : null;
  }

  void _toastFriend(FriendResult r, int today) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isToday = r.number == today;
      final mine = widget.storage.day(r.number);
      final String text;
      if (!isToday) {
        text = '${r.name} solved #${r.number} in ${r.moves} moves. Find it in Past puzzles.';
      } else if (mine?.solved ?? false) {
        final m = mine!.solvedMoves!;
        text = m < r.moves
            ? '${r.name} took ${r.moves} moves. You beat them with $m!'
            : (m == r.moves
                  ? '${r.name} tied you at ${r.moves} moves!'
                  : '${r.name} beat you: ${r.moves} moves vs your $m.');
      } else {
        text = '${r.name} solved today\'s puzzle in ${r.moves} moves. Your turn!';
      }
      showToast(
        context,
        text,
        leading: Avatar(r.name, size: 30),
        duration: const Duration(seconds: 6),
        action: toastAction('Board', _openFriends),
      );
    });
  }

  void _toastReaction(Reaction x) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final mine = widget.storage.day(x.number);
      final what = x.number == _today ? 'today\'s solve' : 'your #${x.number}';
      showToast(
        context,
        mine?.solved ?? false
            ? '${x.from} sent ${x.symbol} for $what!'
            : '${x.from} sent you ${x.symbol}. Solve today\'s puzzle and send yours back!',
        leading: Text(x.symbol, style: const TextStyle(fontSize: 28)),
        duration: const Duration(seconds: 6),
        action: toastAction('Board', _openFriends),
      );
    });
  }

  /// Shares a reaction to a friend's result today (with your own result
  /// when you've solved, so you land on their board too).
  Future<void> _react(BoardEntry friend, int emoji) async {
    final name = await ensureName(context, widget.storage);
    final d = _daily;
    final today = _today;
    String? mine;
    if (d != null && d.status == GameStatus.won) {
      mine = FriendResult(
        name: name.isEmpty ? 'A friend' : name,
        number: d.puzzle.number,
        moves: d.movesUsed,
        attempts: d.attempts,
        streak: widget.storage.stats.currentStreak(d.puzzle.number),
        path: d.history,
      ).encode();
    }
    final text = buildReactionText(
      to: friend.name,
      number: today,
      toMoves: friend.moves,
      emoji: emoji,
      from: name.isEmpty ? 'A friend' : name,
      myResult: mine,
    );
    Analytics.send('Reaction.sent');
    final r = await shareResult(text);
    if (r == ShareOutcome.failed) return;
    await _reactions.markSent(friend.name, today, emoji, today: today);
    if (r == ShareOutcome.copied && mounted) {
      showToast(context, 'Copied. Paste it to ${friend.name}!', icon: Icons.content_copy_rounded);
    }
  }

  int get _today => _daily?.puzzle.number ?? puzzleNumberFor(DateTime.now());

  BoardEntry? _myEntry() {
    final d = _daily;
    if (d == null || d.status != GameStatus.won) return null;
    final rec = widget.storage.day(d.puzzle.number);
    return BoardEntry(
      widget.storage.myName,
      rec?.solvedMoves ?? d.movesUsed,
      rec?.attempts ?? d.attempts,
      widget.storage.stats.currentStreak(d.puzzle.number),
      isMe: true,
      path: List.of(d.history),
    );
  }

  /// Shares today's result (with your link) or, before solving, an invite.
  Future<void> _shareToFriends() async {
    final d = _daily;
    if (d == null) return;
    final plain = plainShareOn(context, widget.storage);
    final name = await ensureName(context, widget.storage);
    final String text;
    if (d.status == GameStatus.won) {
      text = buildShareText(
        puzzle: d.puzzle,
        moves: d.movesUsed,
        stars: d.stars,
        attempts: d.attempts,
        moveColors: d.moveColors,
        streak: widget.storage.stats.currentStreak(d.puzzle.number),
        hints: widget.storage.hintsUsed(d.puzzle.number),
        plain: plain,
        link: resultLink(
          FriendResult(
            name: name.isEmpty ? 'A friend' : name,
            number: d.puzzle.number,
            moves: d.movesUsed,
            attempts: d.attempts,
            streak: widget.storage.stats.currentStreak(d.puzzle.number),
            path: d.history,
            groups: _groups.ids,
          ).encode(),
        ),
      );
    } else {
      text =
          'I\'m playing Daily Sort: one cozy color puzzle a day, same for everyone. Play today\'s with me: $shareUrl';
    }
    Analytics.send('Friends.invited');
    final r = await shareResult(text);
    if (r == ShareOutcome.copied && mounted) {
      showToast(context, 'Copied. Paste it in your group chat!', icon: Icons.content_copy_rounded);
    }
  }

  /// Shares a group's invite, with your result today if you have one.
  Future<void> _inviteGroup(Group g) async {
    final name = await ensureName(context, widget.storage);
    final d = _daily;
    final mine = d != null && d.status == GameStatus.won
        ? FriendResult(
            name: name.isEmpty ? 'A friend' : name,
            number: d.puzzle.number,
            moves: d.movesUsed,
            attempts: d.attempts,
            streak: widget.storage.stats.currentStreak(d.puzzle.number),
            path: d.history,
            groups: _groups.ids,
          ).encode()
        : null;
    final link = groupLink(g.invite(name), result: mine);
    Analytics.send('Group.invited');
    final r = await shareResult(
      'Join our Daily Sort group "${g.name}": one cozy color puzzle a day, and we compare on our own board. $link',
    );
    if (r == ShareOutcome.copied && mounted) {
      showToast(context, 'Invite copied. Paste it in the ${g.name} chat!', icon: Icons.content_copy_rounded);
    }
  }

  /// Phones: a friend's link opens the web, so it can be pasted in here.
  Future<String?> _pasteLink() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    final match = RegExp(r'https?://\S+').firstMatch(text);
    final q = match == null ? null : Uri.tryParse(match.group(0)!)?.queryParameters;
    final said = q == null ? null : await _takeLink(q['r'], q['join']);
    if (!mounted) return said;
    showToast(
      context,
      said ?? 'Copy a friend\'s Daily Sort link first, then tap Paste.',
      icon: said == null ? Icons.content_paste_off_rounded : Icons.check_circle_rounded,
    );
    return said;
  }

  /// Saves a friend's result and/or joins a group from a link. Returns a
  /// line saying what happened, or null if nothing did.
  Future<String?> _takeLink(String? result, String? join) async {
    final today = _today;
    String? said;
    final invite = Group.decodeInvite(join);
    if (invite != null) {
      final (g, inviter) = invite;
      if (await _groups.join(g)) {
        Analytics.send('Group.joined');
        said =
            'You joined ${g.name}${inviter.isEmpty ? '' : ' with $inviter'}. Share your result to show up on its board.';
      } else {
        said = 'You\'re in ${Groups.max} groups already. Leave one to join ${g.name}.';
      }
    }
    final r = FriendResult.decode(result);
    if (r != null && r.number <= today) {
      await _groups.noteResult(r);
      if (await _friends.add(r, today: today)) said ??= '${r.name}\'s result is on your board.';
    }
    if (mounted) setState(() {});
    return said;
  }

  void _openFriends() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    showCozySheet(
      context,
      FriendsSheet(
        storage: widget.storage,
        friends: _friends,
        today: _today,
        me: _myEntry(),
        puzzle: _daily?.puzzle,
        onInvite: _shareToFriends,
        reactions: _reactions,
        onReact: _react,
        groups: _groups,
        league: _league,
        onInviteGroup: _inviteGroup,
        onPasteLink: kIsWeb ? null : _pasteLink,
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  late final Gallery _gallery = Gallery(widget.storage, _puzzles);

  void _openGallery() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    Analytics.send('Gallery.opened');
    showCozySheet(
      context,
      GallerySheet(gallery: _gallery, storage: widget.storage, today: _today, onPastPuzzles: _openArchive),
    );
  }

  void _openArchive() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    showCozySheet(
      context,
      ArchiveSheet(
        today: _today,
        storage: widget.storage,
        premium: widget.premium,
        onPick: (n) {
          Navigator.of(context).pop();
          _playArchive(n);
        },
        onUnlock: _openPaywall,
      ),
    );
  }

  Future<void> _openPaywall({bool reopenArchive = true}) async {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    Analytics.send('Paywall.shown');
    final ok = await showCozySheet<bool>(context, PaywallSheet(premium: widget.premium, storage: widget.storage));
    if (ok == true && mounted) {
      Analytics.send('Plus.bought');
      setState(() {});
      if (reopenArchive) _openArchive();
    }
  }

  Future<void> _playArchive(int number) async {
    _leaveHome();
    if (number == _today) {
      _setMode(false);
      return;
    }
    setState(() {
      _inUnwind = false;
      _archive?.dispose();
      _archive = null;
      _loadingArchive = true;
    });
    final puzzle = await _puzzles.archive(number);
    if (!mounted) return;
    setState(() {
      _loadingArchive = false;
      _archive = GameController(puzzle, widget.storage, archive: true);
    });
  }

  bool _loadingArchive = false;

  void _backToToday() {
    setState(() {
      _archive?.dispose();
      _archive = null;
    });
  }

  /// The advent door being played in Unwind, if any.
  int? _adventDoor;

  Future<void> _newUnwind() async {
    final puzzle = await _puzzles.unwind();
    if (!mounted) return;
    setState(() {
      _unwind?.dispose();
      _unwind = GameController(puzzle, widget.storage);
      _adventDoor = null;
    });
    Future<void>.delayed(const Duration(milliseconds: 1500), _puzzles.prefetchUnwind);
  }

  /// Daily ⇄ Unwind. Each keeps its board exactly as you left it.
  void _setMode(bool unwind) {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    _leaveHome();
    if (!unwind && !_inUnwind && _archive != null) _backToToday();
    if (unwind == _inUnwind) return;
    setState(() => _inUnwind = unwind);
    if (unwind && (_unwind == null || _unwind!.status == GameStatus.won)) _newUnwind();
  }

  /// "Unwind" from the daily result, or "Next puzzle" inside Unwind.
  void _startPractice() {
    if (_inUnwind) {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      _newUnwind();
    } else {
      _setMode(true);
    }
  }

  void _openShop() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    showCozySheet(
      context,
      ShopSheet(
        premium: widget.premium,
        appearance: widget.appearance,
        onPlus: () => _openPaywall(reopenArchive: false),
        onAdvent: _openAdvent,
      ),
    );
  }

  void _openAdvent() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    showCozySheet(
      context,
      AdventSheet(
        premium: widget.premium,
        storage: widget.storage,
        onPlus: () => _openPaywall(reopenArchive: false),
        onPlay: (n) {
          Navigator.of(context).pop();
          _playAdvent(n);
        },
      ),
    );
  }

  /// Plays advent door [n] in Unwind: no move limit.
  Future<void> _playAdvent(int n) async {
    final puzzle = await runInBackground(() => adventPuzzle(n));
    if (!mounted) return;
    setState(() {
      _home = false;
      _inUnwind = true;
      _unwind?.dispose();
      _unwind = GameController(puzzle, widget.storage);
      _adventDoor = n;
    });
  }

  void _openSettings() {
    showCozySheet(
      context,
      SettingsSheet(
        storage: widget.storage,
        appearance: widget.appearance,
        onChanged: () {
          if (mounted) setState(() {});
        },
        onRestored: widget.onRestored,
        onShop: _openShop,
      ),
    );
  }

  void _onWin() {
    if (!Motion.reduced) _confetti.burst();
    final door = _adventDoor;
    if (door != null && _inUnwind) widget.storage.addAdventSolved(door);
    // A calm moment: prepare what comes next.
    if (_inUnwind) {
      _puzzles.prefetchUnwind();
    } else {
      Future<void>.delayed(const Duration(seconds: 2), () => _puzzles.prefetchAhead(DateTime.now()));
    }
    final won = _game;
    final freshDaily = won != null && !won.puzzle.isPractice && !won.archive;
    if (freshDaily) {
      // Today is done: no reminder today, and iCloud gets the new streak.
      DailyReminder.reschedule(widget.storage);
      CloudSync.push(widget.storage);
    }
    Future<void>.delayed(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      final g = _game;
      if (g != null &&
          !g.puzzle.isPractice &&
          !g.archive &&
          streakMilestones.contains(g.streakAfter) &&
          g.streakAfter > g.streakBefore) {
        if (!Motion.reduced) _confetti.burst();
        await showStreakMilestone(context, g.streakAfter);
        if (!mounted) return;
      }
      await _openResults();
      if (mounted && freshDaily && identical(g, won)) unawaited(_afterDailyResults(won));
    });
  }

  /// Once the result sheet of today's solve is closed: maybe ask for a
  /// rating (once, after the 5th perfect solve), or offer the reminder
  /// (once, from the 2nd solve).
  Future<void> _afterDailyResults(GameController g) async {
    final s = widget.storage;
    if (kIsWeb) return;
    if (g.stars == 3 && (s.stats.stars[3] ?? 0) >= 5 && !s.askedReview) {
      await s.setAskedReview();
      try {
        final review = InAppReview.instance;
        if (await review.isAvailable()) {
          Analytics.send('Review.asked');
          await review.requestReview();
        }
      } catch (_) {}
      return;
    }
    if (s.stats.solved >= 2 && !s.dailyReminder && !s.offeredReminder) {
      await s.setOfferedReminder();
      if (!mounted) return;
      final at = TimeOfDay(hour: reminderMinute(s.playMinutes) ~/ 60, minute: reminderMinute(s.playMinutes) % 60);
      showToast(
        context,
        'Want a nudge tomorrow around ${at.format(context)}?',
        icon: Icons.notifications_active_rounded,
        duration: const Duration(seconds: 8),
        action: toastAction('Remind me', () async {
          final ok = await DailyReminder.enable(s);
          Analytics.send('Reminder.on', {'from': 'offer', 'allowed': ok});
        }),
      );
    }
  }

  void _toastTravel(int streak) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showToast(
        context,
        'New time zone? You lost a day on the clock, so your $streak-day streak is safe.',
        icon: Icons.flight_rounded,
        duration: const Duration(seconds: 5),
      );
    });
  }

  void _toastFreezeUsed(int used, int streak) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showToast(
        context,
        used == 1
            ? 'A streak freeze saved your $streak-day streak!'
            : '$used streak freezes saved your $streak-day streak!',
        icon: Icons.ac_unit_rounded,
        color: const Color(0xFF2F6E95),
        duration: const Duration(seconds: 5),
      );
    });
  }

  /// Free hints are counted on daily puzzles; Unwind and Plus are unlimited.
  bool _hintsMetered(GameController g) => !g.puzzle.isPractice && !widget.premium.isUnlocked(PremiumFeature.hints);

  int _freeHintsLeft(GameController g) =>
      (freeHintsPerDay - widget.storage.hintsUsed(g.puzzle.number)).clamp(0, freeHintsPerDay);

  String _hintLabel(GameController g) {
    if (!_hintsMetered(g)) return 'Hint';
    return _freeHintsLeft(g) > 0 ? 'Free hint' : 'More hints';
  }

  Future<void> _useHint() async {
    final g = _game;
    if (g == null || g.status != GameStatus.playing) return;
    if (_hintsMetered(g) && _freeHintsLeft(g) == 0) {
      unawaited(_openPaywall(reopenArchive: false));
      return;
    }
    if (!g.findHint()) return;
    if (!g.puzzle.isPractice) await widget.storage.addHint(g.puzzle.number);
    if (!mounted) return;
    setState(() {});
    if (g.hintUndo > 0) {
      showToast(
        context,
        g.hintUndo == 1
            ? 'Undo 1 move first. From here it can\'t be sorted in the moves left.'
            : 'Undo ${g.hintUndo} moves first. From here it can\'t be sorted in the moves left.',
        icon: Icons.undo_rounded,
        duration: const Duration(seconds: 5),
      );
    }
  }

  void _openStreak() {
    final d = _daily;
    if (d == null) return;
    showCozySheet(
      context,
      StreakSheet(
        stats: widget.storage.stats,
        today: d.puzzle.number,
        solvedToday: d.status == GameStatus.won,
        onUnwind: () => _setMode(true),
      ),
    );
  }

  Future<void> _openResults({bool statsOnly = false}) async {
    final g = _game;
    if (g == null) return;
    await showCozySheet(
      context,
      ResultSheet(
        game: g,
        storage: widget.storage,
        premium: widget.premium,
        showResult: !statsOnly,
        onPractice: _startPractice,
        friends: _friends.forDay(g.puzzle.number),
        me: g.archive ? null : _myEntry(),
        onFriends: _openFriends,
        onShareToFriends: _shareToFriends,
        onArchive: _openArchive,
        onPlus: _openPaywall,
        onGallery: _openGallery,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = _game;
    return Scaffold(
      backgroundColor: Palette.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SkyBackground()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                // Screens cross-fade with a small rise instead of cutting.
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: Motion.reduced ? 0 : 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(anim),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                  child: KeyedSubtree(key: ValueKey(_screenName(g)), child: _screen(g)),
                ),
              ),
            ),
          ),
          Positioned.fill(child: Confetti(controller: _confetti)),
        ],
      ),
    );
  }

  /// Which screen shows: the switch animates when this changes.
  Object _screenName(GameController? g) {
    if (_tutorial) return 'tutorial';
    if (_home) return 'home';
    if (g == null || (_loadingArchive && !_inUnwind)) return 'loading';
    return g;
  }

  Widget _screen(GameController? g) {
    return _tutorial
        ? TutorialView(storage: widget.storage, onDone: _tutorialDone)
        : _home
        ? HomeView(
            storage: widget.storage,
            daily: _daily,
            onPlay: _playFromHome,
            onUnwind: () => _setMode(true),
            onArchive: _openArchive,
            onGallery: _openGallery,
            onExtras: _openShop,
            onStats: () => _openResults(statsOnly: _daily?.status != GameStatus.won),
            onSettings: _openSettings,
            onHowTo: () => showCozySheet(context, const HowToSheet()),
            onStreak: _openStreak,
          )
        : g == null || (_loadingArchive && !_inUnwind)
        ? LoadingView(unwind: _inUnwind, onBack: _daily == null ? null : () => _setMode(false))
        : _buildGame(g);
  }

  Widget _buildGame(GameController g) {
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) {
        final t = PerfLog.start();
        final w = _gameColumn(g);
        PerfLog.stop('screen: rebuild', t);
        return w;
      },
    );
  }

  Widget _gameColumn(GameController g) {
    final p = g.puzzle;
    // Read saved data once per rebuild (it's JSON under the hood).
    final friendsToday = p.isPractice || g.archive ? const <FriendResult>[] : _friends.forDay(p.number);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  IconBtn(Icons.home_rounded, 'Menu', _goHome),
                  IconBtn(Icons.tune_rounded, 'Settings', _openSettings),
                  const Spacer(),
                  IconBtn(Icons.people_alt_rounded, 'Friends', _openFriends),
                  IconBtn(
                    Icons.bar_chart_rounded,
                    'Statistics',
                    () => _openResults(statsOnly: g.status != GameStatus.won),
                  ),
                ],
              ),
              ModeSwitch(unwind: _inUnwind, onChanged: _setMode),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SecretTaps(
          child: Text(
            _adventDoor != null && _inUnwind ? 'DOOR $_adventDoor' : (p.isPractice ? 'UNWIND' : 'DAILY SORT'),
            style: Palette.display(size: 38, spacing: 2).copyWith(
              shadows: const [
                Shadow(color: Color(0xFFFFC23F), offset: Offset(0, 3)),
                Shadow(color: Color(0x33000000), offset: Offset(0, 5), blurRadius: 6),
              ],
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          p.isPractice
              ? (_adventDoor != null
                    ? 'Advent calendar · December $_adventDoor · par ${p.par}'
                    : 'No limits, just breathe · par ${p.par}')
              : (g.archive
                    ? '#${p.number}  ·  ${dayLabel(p.day)}  ·  archive  ·  par ${p.par}'
                    : '#${p.number}  ·  ${dayLabel(p.day)}  ·  ${difficultyLabel(p.difficulty)}  ·  par ${p.par}'),
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            MovesPill(
              used: g.movesUsed,
              limit: p.isPractice ? null : p.moveLimit,
              // Two moves left or fewer: the count turns warm red.
              warn: !p.isPractice && g.movesLeft <= 2 && g.status == GameStatus.playing,
            ),
            if (g.archive) ...[
              const SizedBox(width: 10),
              TodayPill(onTap: () => _setMode(false)),
            ] else if (!p.isPractice) ...[
              const SizedBox(width: 10),
              Builder(
                builder: (context) {
                  final stats = widget.storage.stats;
                  return StreakFlame(
                    streak: stats.currentStreak(p.number),
                    litToday: g.status == GameStatus.won,
                    freezes: stats.freezes,
                    onTap: _openStreak,
                  );
                },
              ),
            ],
          ],
        ),
        // The day's twist and the advent door share one row.
        if (p.twist != Twist.classic || (!p.isPractice && !g.archive && adventSeason(DateTime.now()))) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (p.twist != Twist.classic) TwistChip(puzzle: p),
              if (!p.isPractice && !g.archive && adventSeason(DateTime.now())) AdventChip(onTap: _openAdvent),
            ],
          ),
        ],
        // Only when it says something the pill doesn't: solved, or out of moves.
        if (g.status != GameStatus.playing) ...[
          const SizedBox(height: 8),
          Text(
            g.status == GameStatus.won
                ? 'Solved!  ·  par ${p.par}'
                // Players who run out wonder if it was even possible.
                : 'Proven solvable in ${p.par}  ·  try again?',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.inkSoft),
          ),
        ],
        if (friendsToday.isNotEmpty) ...[
          const SizedBox(height: 8),
          FriendsChip(
            today: friendsToday,
            myMoves: g.status == GameStatus.won ? g.movesUsed : null,
            onTap: _openFriends,
          ),
        ],
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: BoardView(key: ObjectKey(g), game: g, onWinAnimationDone: _onWin, breathe: p.isPractice),
          ),
        ),
        GameBottomBar(
          game: g,
          onResults: _openResults,
          onNext: _startPractice,
          onHint: _useHint,
          hintLabel: _hintLabel(g),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
