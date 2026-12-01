part of 'game_screen.dart';

/// Friends on the game screen: results and group invites arriving by link,
/// sharing yours, reactions and the friends sheet. Everything travels in
/// links (see friends.dart); there is no server.
mixin _FriendLinks on State<GameScreen> {
  // From the game screen.
  GameController? get _daily;
  Puzzles get _puzzles;
  int get _today;

  late final Friends _friends = Friends(widget.storage);
  late final Reactions _reactions = Reactions(widget.storage);
  late final Groups _groups = Groups(widget.storage);
  late final League _league = League(widget.storage, _friends, _puzzles);
  Reaction? _incomingReaction;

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
        text = '${r.name} solved #${r.number} in ${r.moves} moves. Find it in My puzzles.';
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
      mine = myResult(d, widget.storage, name).encode();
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
        link: resultLink(myResult(d, widget.storage, name).encode()),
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
    final mine = d != null && d.status == GameStatus.won ? myResult(d, widget.storage, name).encode() : null;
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
    unawaited(
      showCozySheet<void>(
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
      }),
    );
  }
}
