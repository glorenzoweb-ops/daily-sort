import 'package:material_ui/material_ui.dart';

import '../services/friends.dart';
import '../services/league.dart';
import 'palette.dart';
import 'social.dart';

/// Everyone, then each group, then "New group".
class GroupChips extends StatelessWidget {
  final List<Group> groups;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final VoidCallback onNew;
  const GroupChips({
    super.key,
    required this.groups,
    required this.selected,
    required this.onSelect,
    required this.onNew,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, bool on, VoidCallback onTap, {IconData? icon}) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: on ? Palette.ink : Palette.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? Palette.ink : Palette.tubeStroke, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: on ? Palette.onInk : Palette.ink),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: on ? Palette.onInk : Palette.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('Everyone', selected == null, () => onSelect(null)),
          for (final g in groups) chip(g.name, selected == g.id, () => onSelect(g.id)),
          if (groups.length < Groups.max) chip('New group', false, onNew, icon: Icons.add_rounded),
        ],
      ),
    );
  }
}

/// Today ⇄ This week.
class BoardSwitch extends StatelessWidget {
  final bool week;
  final ValueChanged<bool> onChanged;
  const BoardSwitch({super.key, required this.week, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool on, bool value) => Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: on ? Palette.card : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              boxShadow: on ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))] : null,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: on ? Palette.ink : Palette.inkSoft),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Palette.panel, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [seg('Today', !week, false), seg('This week', week, true)]),
    );
  }
}

/// The weekly league: stars from each daily, Monday to Sunday. Nobody moves
/// down; everyone starts fresh on Monday.
class LeagueView extends StatelessWidget {
  final List<LeagueRow> rows;
  final (LeagueRow, int)? lastWinner;

  /// Days of the week so far (1 on Monday, 7 on Sunday).
  final int daysSoFar;
  const LeagueView({super.key, required this.rows, required this.daysSoFar, this.lastWinner});

  @override
  Widget build(BuildContext context) {
    final me = rows.firstWhere((r) => r.isMe, orElse: () => const LeagueRow('', true, [], 0));
    final soft = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.inkSoft);
    final left = 7 - daysSoFar;
    final w = lastWinner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Your own progress first, so the week is about you, not the rank.
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: Palette.picked,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Palette.gold, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Your week', style: Palette.display(size: 18)),
                  const Spacer(),
                  Text('${me.stars}', style: Palette.display(size: 22)),
                  Text(' of ${League.maxStars} ⭐', style: soft),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: me.stars / League.maxStars,
                  minHeight: 10,
                  color: Palette.gold,
                  backgroundColor: Palette.card,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                left == 0
                    ? 'Last day of the week. A new one starts tomorrow.'
                    : '$left ${left == 1 ? 'day' : 'days'} left · up to ${left * 3} more stars',
                style: soft,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < rows.length; i++) _LeagueRowView(rank: i + 1, row: rows[i]),
        if (rows.length == 1) ...[
          const SizedBox(height: 6),
          Text('Friends join the week when they share a result with you.', textAlign: TextAlign.center, style: soft),
        ],
        const SizedBox(height: 10),
        if (w != null)
          Text(
            '👑 Last week: ${w.$1.isMe ? 'you' : w.$1.name} won with ${w.$2} stars',
            textAlign: TextAlign.center,
            style: soft.copyWith(color: Palette.ink, fontWeight: FontWeight.w800),
          ),
        const SizedBox(height: 4),
        Text(
          'Stars add up Monday to Sunday. Everyone starts fresh each week.',
          textAlign: TextAlign.center,
          style: soft,
        ),
      ],
    );
  }
}

class _LeagueRowView extends StatelessWidget {
  final int rank;
  final LeagueRow row;
  const _LeagueRowView({required this.rank, required this.row});

  @override
  Widget build(BuildContext context) {
    const medals = ['🥇', '🥈', '🥉'];
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final r = row;
    return Semantics(
      label:
          '${r.isMe ? 'You' : r.name}, ${r.stars} stars this week, '
          '${r.solved} ${r.solved == 1 ? 'day' : 'days'} solved',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: r.isMe ? Palette.picked : Palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: r.isMe ? Palette.gold : Palette.line, width: 1.5),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                r.stars > 0 && rank <= 3 ? medals[rank - 1] : '$rank',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Palette.inkSoft),
              ),
            ),
            const SizedBox(width: 6),
            Avatar(r.isMe ? (r.name.isEmpty ? 'Me' : r.name) : r.name, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.isMe ? 'You' : r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Palette.ink),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (var i = 0; i < r.days.length; i++)
                        Tooltip(
                          message: names[i],
                          child: Container(
                            width: 12,
                            height: 12,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: switch (r.days[i]) {
                                null => Colors.transparent,
                                0 => Palette.panel,
                                3 => Palette.gold,
                                _ => Palette.gold.withValues(alpha: 0.45),
                              },
                              border: Border.all(
                                color: r.days[i] == null ? Palette.line : Palette.tubeStroke,
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Text('${r.stars}', style: Palette.display(size: 22)),
            Text(' ⭐', style: TextStyle(fontSize: 13, color: Palette.inkSoft)),
          ],
        ),
      ),
    );
  }
}

/// Asks for a new group's name. Returns it, or null.
Future<String?> askGroupName(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _GroupNameDialog());

class _GroupNameDialog extends StatefulWidget {
  const _GroupNameDialog();
  @override
  State<_GroupNameDialog> createState() => _GroupNameDialogState();
}

class _GroupNameDialogState extends State<_GroupNameDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.card,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    title: Text('New group', textAlign: TextAlign.center, style: Palette.display(size: 24)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Family, the office, the book club… It gets its own board and weekly league.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _c,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Palette.ink),
          decoration: InputDecoration(
            hintText: 'Group name',
            counterText: '',
            filled: true,
            fillColor: Palette.background,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
      ],
    ),
    actionsAlignment: MainAxisAlignment.spaceBetween,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          'Cancel',
          style: TextStyle(fontWeight: FontWeight.w800, color: Palette.inkSoft),
        ),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Palette.ink,
          foregroundColor: Palette.onInk,
          shape: const StadiumBorder(),
          textStyle: Palette.body(weight: FontWeight.w900),
        ),
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Create'),
      ),
    ],
  );
}

/// Pick which friends are in a group. Returns the new member list, or null.
Future<List<String>?> pickMembers(BuildContext context, Group group, List<String> friends) => showDialog<List<String>>(
  context: context,
  builder: (_) => _MembersDialog(group: group, friends: friends),
);

class _MembersDialog extends StatefulWidget {
  final Group group;
  final List<String> friends;
  const _MembersDialog({required this.group, required this.friends});
  @override
  State<_MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends State<_MembersDialog> {
  late final _on = {for (final m in widget.group.members) m.toLowerCase()};
  late final _names = {
    for (final n in [...widget.group.members, ...widget.friends]) n.toLowerCase(): n,
  }.values.toList();

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Palette.card,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    title: Text(widget.group.name, textAlign: TextAlign.center, style: Palette.display(size: 24)),
    content: SizedBox(
      width: 320,
      child: _names.isEmpty
          ? Text(
              'Friends who share a result with you can be added here. Or send the group link: whoever joins shows up '
              'on their own.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final n in _names)
                  CheckboxListTile(
                    value: _on.contains(n.toLowerCase()),
                    activeColor: Palette.gold,
                    checkColor: Palette.navy,
                    contentPadding: EdgeInsets.zero,
                    secondary: Avatar(n, size: 30),
                    title: Text(
                      n,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Palette.ink),
                    ),
                    onChanged: (v) =>
                        setState(() => v == true ? _on.add(n.toLowerCase()) : _on.remove(n.toLowerCase())),
                  ),
              ],
            ),
    ),
    actionsAlignment: MainAxisAlignment.spaceBetween,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          'Cancel',
          style: TextStyle(fontWeight: FontWeight.w800, color: Palette.inkSoft),
        ),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Palette.ink,
          foregroundColor: Palette.onInk,
          shape: const StadiumBorder(),
          textStyle: Palette.body(weight: FontWeight.w900),
        ),
        onPressed: () => Navigator.pop(context, [
          for (final n in _names)
            if (_on.contains(n.toLowerCase())) n,
        ]),
        child: const Text('Save'),
      ),
    ],
  );
}
