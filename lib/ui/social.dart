import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/daily.dart';
import '../game/game_controller.dart';
import '../services/friends.dart';
import '../services/league.dart';
import '../services/reactions.dart';
import '../services/share.dart';
import '../services/storage.dart';
import 'duel.dart';
import 'groups.dart';
import 'palette.dart';
import 'sheets.dart';
import 'squish.dart';
import 'styles.dart';

/// Asks once for the name friends will see. Returns the name, or '' if the
/// player skipped (we don't ask again).
Future<String> ensureName(BuildContext context, Storage storage) async {
  if (storage.myName.isNotEmpty || storage.askedName) return storage.myName;
  final name = await showDialog<String>(context: context, builder: (_) => const _NameDialog());
  await storage.setAskedName();
  final clean = cleanName(name ?? '');
  if (clean.isNotEmpty) await storage.setMyName(clean);
  return clean;
}

/// Your result on [g] as it travels in links: moves, tries, streak, the
/// solve itself (for duels) and your groups (for group boards).
FriendResult myResult(GameController g, Storage storage, String name) => FriendResult(
  name: name.isEmpty ? 'A friend' : name,
  number: g.puzzle.number,
  moves: g.movesUsed,
  attempts: g.attempts,
  streak: g.archive ? 0 : storage.stats.currentStreak(g.puzzle.number),
  path: List.of(g.history),
  groups: Groups(storage).ids,
);

class _NameDialog extends StatefulWidget {
  const _NameDialog();
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text('Who\'s sorting?', textAlign: TextAlign.center, style: Palette.display(size: 24)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Friends who open your link will see this name on their board.',
            textAlign: TextAlign.center,
            style: Styles.note,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            maxLength: 16,
            textCapitalization: TextCapitalization.words,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.ink),
            decoration: InputDecoration(
              hintText: 'Your first name',
              counterText: '',
              filled: true,
              fillColor: Palette.background,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.card), borderSide: BorderSide.none),
            ),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: Text(
            'Skip',
            style: TextStyle(fontWeight: FontWeight.w800, color: Palette.inkSoft),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Palette.ink,
            foregroundColor: Palette.onInk,
            shape: const StadiumBorder(),
          ),
          onPressed: () => Navigator.pop(context, _c.text),
          child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

Color avatarColor(String name) => Palette.balls[name.toLowerCase().hashCode.abs() % 5];

class Avatar extends StatelessWidget {
  final String name;
  final double size;
  const Avatar(this.name, {super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final c = avatarColor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(c, Colors.white, 0.25)!, c],
        ),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x22241A10), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: Palette.display(size: size * 0.46, color: c == Palette.balls[1] ? Palette.navy : Colors.white),
      ),
    );
  }
}

/// One ranked row: medal, avatar, name, moves.
class BoardRow extends StatelessWidget {
  final int rank;
  final BoardEntry e;

  /// On your row: the reactions friends sent you for this day.
  final List<Reaction> received;

  /// On a friend's row: the reaction you sent (index into [reactionEmoji]),
  /// and what to do when you pick one. No button when [onReact] is null.
  final int? sent;
  final ValueChanged<int>? onReact;

  /// Opens the side-by-side replay (a "vs" tag shows when set).
  final VoidCallback? onTap;
  const BoardRow({
    super.key,
    required this.rank,
    required this.e,
    this.received = const [],
    this.sent,
    this.onReact,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final row = _row();
    if (onTap == null) return row;
    return Semantics(
      button: true,
      hint: 'Watch your solves side by side',
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row),
    );
  }

  Widget _row() {
    const medals = ['🥇', '🥈', '🥉'];
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: e.isMe ? Palette.picked : Palette.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: e.isMe ? Palette.goldEdge : Palette.line, width: 1.5),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              rank <= 3 ? medals[rank - 1] : '$rank',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Palette.inkSoft),
            ),
          ),
          const SizedBox(width: 6),
          Avatar(e.isMe ? (e.name.isEmpty ? 'Me' : e.name) : e.name, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.isMe ? 'You' : e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Styles.title),
                Text(
                  [
                    e.attempts == 1 ? '1st try' : '${ordinal(e.attempts)} try',
                    if (e.streak >= 2) '🔥${e.streak}',
                  ].join('  ·  '),
                  style: Styles.tiny,
                ),
                if (received.isNotEmpty)
                  Text(
                    received.map((r) => '${r.from} ${r.symbol}').join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.ink),
                  ),
              ],
            ),
          ),
          if (onTap != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(color: Palette.navy, borderRadius: BorderRadius.circular(Radii.small)),
              child: const Text(
                'VS',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Palette.gold),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text('${e.moves}', style: Palette.display(size: 22)),
          Text(
            ' moves',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.inkSoft),
          ),
          if (onReact != null) ...[const SizedBox(width: 8), _ReactButton(sent: sent, onReact: onReact!)],
        ],
      ),
    );
  }
}

/// Today's friends board: everyone who sent you today's result, plus you.
class FriendsSheet extends StatefulWidget {
  final Storage storage;
  final Friends friends;
  final int today;

  /// Your own result today, if solved.
  final BoardEntry? me;

  /// Shares your result (or an invite if you haven't solved yet).
  final Future<void> Function() onInvite;

  final Reactions reactions;

  /// Today's puzzle, for watching a friend's solve next to yours.
  final DailyPuzzle? puzzle;

  /// Sends a friend a reaction to today's result.
  final Future<void> Function(BoardEntry friend, int emoji) onReact;

  /// Your groups, and the weekly league.
  final Groups groups;
  final League league;

  /// Shares a group's invite link.
  final Future<void> Function(Group group) onInviteGroup;

  /// Reads a friend's link from the clipboard (phones, where links open the
  /// web). Null on the web. Returns what it added, for the toast.
  final Future<String?> Function()? onPasteLink;

  const FriendsSheet({
    super.key,
    required this.storage,
    required this.friends,
    required this.today,
    required this.me,
    required this.onInvite,
    required this.reactions,
    required this.onReact,
    required this.groups,
    required this.league,
    required this.onInviteGroup,
    this.onPasteLink,
    this.puzzle,
  });

  @override
  State<FriendsSheet> createState() => _FriendsSheetState();
}

class _FriendsSheetState extends State<FriendsSheet> {
  late final _name = TextEditingController(text: widget.storage.myName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Opens "you vs friend" on a friend's row, once you've both solved
  /// today (never before: their moves would give the puzzle away).
  VoidCallback? _duelFor(BoardEntry e) {
    final me = widget.me, puzzle = widget.puzzle;
    if (e.isMe || me == null || puzzle == null || e.path.isEmpty || me.path.isEmpty) return null;
    return () => showCozySheet<void>(
      context,
      DuelSheet(puzzle: puzzle, myName: me.name, friendName: e.name, myPath: me.path, friendPath: e.path),
    );
  }

  /// The group whose board is showing (null: everyone).
  String? _groupId;
  bool _week = false;
  Future<(List<LeagueRow>, (LeagueRow, int)?)>? _weekRows;

  Group? get _group => _groupId == null ? null : widget.groups.byId(_groupId!);

  void _loadWeek() {
    final g = _group;
    _weekRows = () async {
      final rows = await widget.league.week(widget.today, group: g);
      final last = await widget.league.lastWinner(widget.today, group: g);
      return (rows, last);
    }();
  }

  void _select(String? id) => setState(() {
    _groupId = id;
    if (_week) _loadWeek();
  });

  Future<void> _newGroup() async {
    final name = await askGroupName(context);
    if (name == null || !mounted) return;
    final g = await widget.groups.create(name);
    if (g == null || !mounted) return;
    _select(g.id);
    await widget.onInviteGroup(g);
  }

  Future<void> _members(Group g) async {
    final picked = await pickMembers(context, g, widget.friends.names);
    if (picked == null) return;
    await widget.groups.setMembers(g.id, picked);
    if (mounted) _select(g.id);
  }

  Future<void> _leave(Group g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('Leave ${g.name}?', textAlign: TextAlign.center, style: Palette.display(size: 22)),
        content: Text(
          'Its board goes away on this phone. Your friends stay on Everyone.',
          textAlign: TextAlign.center,
          style: Styles.note,
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Stay',
              style: TextStyle(fontWeight: FontWeight.w800, color: Palette.inkSoft),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Leave',
              style: TextStyle(fontWeight: FontWeight.w900, color: Palette.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.groups.leave(g.id);
    if (mounted) _select(null);
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    bool inGroup(String name) => group == null || group.has(name);
    final today = widget.friends.forDay(widget.today).where((r) => inGroup(r.name)).toList();
    final rows = rankDay(today, me: widget.me);
    final waiting = (group?.members ?? widget.friends.names)
        .where((n) => !today.any((r) => r.name.toLowerCase() == n.toLowerCase()))
        .toList();
    final soft = Styles.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(group?.name ?? (_week ? 'Friends this week' : 'Friends today')),
        const SizedBox(height: 12),
        GroupChips(groups: widget.groups.all, selected: _groupId, onSelect: _select, onNew: _newGroup),
        const SizedBox(height: 10),
        BoardSwitch(
          week: _week,
          onChanged: (w) => setState(() {
            _week = w;
            if (w) _loadWeek();
          }),
        ),
        const SizedBox(height: 12),
        if (_week)
          FutureBuilder(
            future: _weekRows,
            builder: (context, snap) {
              final d = snap.data;
              if (d == null) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: Palette.gold)),
                );
              }
              return LeagueView(rows: d.$1, lastWinner: d.$2, daysSoFar: dayForNumber(widget.today).weekday);
            },
          )
        else ...[
          Text(
            widget.me == null && today.isNotEmpty
                ? 'Solve today\'s puzzle to take your place.'
                : 'Fewest moves wins. Tap a friend to watch both solves side by side.',
            textAlign: TextAlign.center,
            style: soft,
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            group == null ? const _EmptyBoard() : _EmptyGroup(group)
          else
            for (var i = 0; i < rows.length; i++)
              BoardRow(
                onTap: _duelFor(rows[i]),
                rank: i + 1,
                e: rows[i],
                received: rows[i].isMe ? widget.reactions.forDay(widget.today) : const [],
                sent: rows[i].isMe ? null : widget.reactions.sentTo(rows[i].name, widget.today),
                onReact: rows[i].isMe
                    ? null
                    : (emoji) async {
                        await widget.onReact(rows[i], emoji);
                        if (mounted) setState(() {});
                      },
              ),
          if (waiting.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Waiting on ${waiting.take(4).join(', ')}${waiting.length > 4 ? ' and ${waiting.length - 4} more' : ''}',
              textAlign: TextAlign.center,
              style: soft.copyWith(fontSize: 13),
            ),
          ],
        ],
        if (group != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SmallButton(
                  label: 'Invite',
                  icon: Icons.person_add_alt_1_rounded,
                  onTap: () => widget.onInviteGroup(group),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SmallButton(label: 'Members', icon: Icons.group_rounded, onTap: () => _members(group)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SmallButton(label: 'Leave', icon: Icons.logout_rounded, onTap: () => _leave(group)),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        BigButton(
          label: widget.me == null ? 'Invite friends' : 'Send my result',
          icon: Icons.ios_share_rounded,
          onTap: () async {
            await widget.onInvite();
            if (mounted) setState(() => _name.text = widget.storage.myName);
          },
        ),
        if (widget.onPasteLink != null) ...[
          const SizedBox(height: 8),
          SmallButton(
            label: 'Paste a friend\'s link',
            icon: Icons.content_paste_rounded,
            onTap: () async {
              await widget.onPasteLink!();
              if (mounted) setState(() {});
            },
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Text('Your name', style: Styles.noteStrong),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _name,
                maxLength: 16,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Palette.ink),
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  hintText: 'So friends know it\'s you',
                  hintStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.inkSoft),
                  filled: true,
                  fillColor: Palette.background,
                  // A hairline edge, so the field reads as a field on any surface.
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.medium),
                    borderSide: BorderSide(color: Palette.line, width: 1.5),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.medium),
                    borderSide: BorderSide(color: Palette.goldEdge, width: 1.5),
                  ),
                ),
                onChanged: (v) {
                  unawaited(widget.storage.setMyName(cleanName(v)));
                  unawaited(widget.storage.setAskedName());
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EmptyGroup extends StatelessWidget {
  final Group group;
  const _EmptyGroup(this.group);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Palette.background, borderRadius: BorderRadius.circular(Radii.card)),
    child: Column(
      children: [
        const IconBadge(Icons.home_rounded, Hue.green, size: 48),
        const SizedBox(height: 6),
        Text(
          'Send the ${group.name} link to the group chat. Whoever joins and shares a result lands on this board.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w700, color: Palette.ink),
        ),
      ],
    ),
  );
}

class _EmptyBoard extends StatelessWidget {
  const _EmptyBoard();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Palette.background, borderRadius: BorderRadius.circular(Radii.card)),
    child: Column(
      children: [
        const IconBadge(Icons.waving_hand_rounded, Hue.gold, size: 48),
        const SizedBox(height: 6),
        Text(
          'Send your result to a friend or a group chat. When they solve and share back, they show up here, ranked.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w700, color: Palette.ink),
        ),
      ],
    ),
  );
}

/// The little "Ana solved it in 13" line above the board.
class FriendsChip extends StatelessWidget {
  final List<FriendResult> today;
  final int? myMoves;
  final VoidCallback onTap;
  const FriendsChip({super.key, required this.today, required this.myMoves, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final best = [...today]..sort((a, b) => a.moves.compareTo(b.moves));
    final top = best.first;
    final others = today.length - 1;
    final String text;
    if (myMoves == null) {
      text = others == 0
          ? '${top.name} solved it in ${top.moves}. Beat that!'
          : '${top.name} leads with ${top.moves} moves · ${others + 1} friends played';
    } else {
      final beaten = today.where((f) => f.moves > myMoves!).length;
      text = beaten == today.length
          ? 'You\'re top of your friends today!'
          : 'You beat $beaten of ${today.length} ${today.length == 1 ? 'friend' : 'friends'} today';
    }
    return Squish(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
          decoration: BoxDecoration(
            color: Palette.card,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: Palette.tubeStroke, width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x1A241A10), blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24.0 + 14 * (best.length.clamp(1, 3) - 1),
                height: 24,
                child: Stack(
                  children: [
                    for (var i = 0; i < best.length.clamp(1, 3); i++)
                      Positioned(left: i * 14.0, child: Avatar(best[i].name, size: 24)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: Styles.labelSmall),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Send a friend a reaction to their result: 👏 🔥 😮 😂.
class _ReactButton extends StatelessWidget {
  final int? sent;
  final ValueChanged<int> onReact;
  const _ReactButton({required this.sent, required this.onReact});

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: 'React',
    onSelected: onReact,
    color: Palette.card,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
    position: PopupMenuPosition.under,
    itemBuilder: (_) => [
      for (var i = 0; i < reactionEmoji.length; i++)
        PopupMenuItem<int>(
          value: i,
          height: 44,
          child: Text(reactionEmoji[i], style: const TextStyle(fontSize: 24)),
        ),
    ],
    child: Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: sent == null ? Palette.panel : Palette.picked,
        border: Border.all(color: sent == null ? Palette.line : Palette.goldEdge, width: 1.5),
      ),
      child: sent == null
          ? Icon(Icons.add_reaction_outlined, size: 19, color: Palette.inkSoft)
          : Text(reactionEmoji[sent!], style: const TextStyle(fontSize: 18)),
    ),
  );
}
