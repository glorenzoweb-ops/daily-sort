import 'dart:convert';
import 'dart:math' as math;

import '../game/board.dart';
import 'storage.dart';

/// A daily result someone sent you (or yours, ready to send).
///
/// There is no server: results travel inside the share link
/// (`...daily-sort/?r=2-13-1-5-Ana`). When a friend opens your link, you
/// land on their board, and when they share back, they land on yours. That
/// is how daily-puzzle groups already work in group chats.
class FriendResult {
  final String name;
  final int number;
  final int moves;
  final int attempts;
  final int streak;

  /// The moves of the solve, for watching it side by side with yours
  /// (empty from older links).
  final List<Move> path;

  /// The groups the sender is in (see [Groups]), so they land on the
  /// right group boards.
  final List<String> groups;

  const FriendResult({
    required this.name,
    required this.number,
    required this.moves,
    this.attempts = 1,
    this.streak = 0,
    this.path = const [],
    this.groups = const [],
  });

  /// Short and readable in a link: number-moves-attempts-streak-name, then
  /// `!` and the group ids (dot-separated), then `~` and the moves, two
  /// characters each (from and to tube).
  String encode() =>
      '$number-$moves-$attempts-$streak-${Uri.encodeComponent(name)}'
      '${groups.isEmpty ? '' : '!${groups.join('.')}'}'
      '${path.isEmpty ? '' : '~${encodePath(path)}'}';

  static FriendResult? decode(String? raw) {
    if (raw == null) return null;
    var path = const <Move>[];
    final tilde = raw.lastIndexOf('~');
    if (tilde >= 0) {
      path = decodePath(raw.substring(tilde + 1)) ?? const [];
      raw = raw.substring(0, tilde);
    }
    var groups = const <String>[];
    final bang = raw.lastIndexOf('!');
    if (bang >= 0) {
      groups = raw.substring(bang + 1).split('.').where(Group.validId).take(8).toList();
      raw = raw.substring(0, bang);
    }
    final parts = raw.split('-');
    if (parts.length < 5) return null;
    final nums = parts.take(4).map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return null;
    final [number!, moves!, attempts!, streak!] = nums;
    if (number < 1 || number > 100000 || moves < 1 || moves > 99) return null;
    if (attempts < 1 || attempts > 999 || streak < 0 || streak > 100000) return null;
    String name;
    try {
      name = Uri.decodeComponent(parts.skip(4).join('-'));
    } catch (_) {
      return null;
    }
    name = cleanName(name);
    if (name.isEmpty) name = 'A friend';
    // A path that doesn't match the move count is ignored.
    if (path.length != moves) path = const [];
    return FriendResult(
      name: name,
      number: number,
      moves: moves,
      attempts: attempts,
      streak: streak,
      path: path,
      groups: groups,
    );
  }

  Map<String, dynamic> toJson() => {
    'n': name,
    'p': number,
    'm': moves,
    'a': attempts,
    's': streak,
    if (path.isNotEmpty) 'mv': encodePath(path),
  };

  static FriendResult fromJson(Map<String, dynamic> j) => FriendResult(
    name: j['n'] as String,
    number: j['p'] as int,
    moves: j['m'] as int,
    attempts: j['a'] as int? ?? 1,
    streak: j['s'] as int? ?? 0,
    path: decodePath(j['mv'] as String? ?? '') ?? const [],
  );
}

/// Moves as text: each move is two base-36 digits (from, to).
String encodePath(List<Move> path) =>
    [for (final m in path) '${m.from.toRadixString(36)}${m.to.toRadixString(36)}'].join();

List<Move>? decodePath(String raw) {
  if (raw.isEmpty || raw.length.isOdd || raw.length > 400) return null;
  final out = <Move>[];
  for (var i = 0; i < raw.length; i += 2) {
    final a = int.tryParse(raw[i], radix: 36), b = int.tryParse(raw[i + 1], radix: 36);
    if (a == null || b == null) return null;
    out.add(Move(a, b));
  }
  return out;
}

/// Trims, drops control characters and keeps names short.
String cleanName(String raw) {
  final s = raw.replaceAll(RegExp(r'[\u0000-\u001F\u007F<>~!]'), '').trim().replaceAll(RegExp(r'\s+'), ' ');
  return s.length > 16 ? s.substring(0, 16).trim() : s;
}

/// Friends' results kept on this device.
class Friends {
  final Storage storage;
  Friends(this.storage);

  static const keepDays = 30;

  /// A fresh list each time; the saved text is decoded only when it changed
  /// (the friends sheet reads it several times per redraw).
  List<FriendResult> get all {
    final raw = storage.friendsRaw;
    if (raw == null) return [];
    if (!identical(raw, _raw) && raw != _raw) {
      try {
        _all = (jsonDecode(raw) as List).map((e) => FriendResult.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        _all = const [];
      }
      _raw = raw;
    }
    return List.of(_all);
  }

  String? _raw;
  List<FriendResult> _all = const [];

  /// Adds (or replaces) a friend's result for that day. Ignores your own.
  Future<bool> add(FriendResult r, {required int today}) async {
    final me = storage.myName;
    if (me.isNotEmpty && r.name.toLowerCase() == me.toLowerCase()) return false;
    final list = all
      ..removeWhere((e) => e.number == r.number && e.name.toLowerCase() == r.name.toLowerCase())
      ..removeWhere((e) => e.number < today - keepDays)
      ..add(r);
    await storage.setFriendsRaw(jsonEncode(list.map((e) => e.toJson()).toList()));
    return true;
  }

  /// Everyone who has ever sent you a result, most recent first.
  List<String> get names {
    final seen = <String>{};
    final out = <String>[];
    for (final r in all.reversed) {
      if (seen.add(r.name.toLowerCase())) out.add(r.name);
    }
    return out;
  }

  List<FriendResult> forDay(int number) => all.where((r) => r.number == number).toList();
}

/// A row on the friends board.
class BoardEntry {
  final String name;
  final int moves;
  final int attempts;
  final int streak;
  final bool isMe;
  final List<Move> path;
  const BoardEntry(this.name, this.moves, this.attempts, this.streak, {this.isMe = false, this.path = const []});
}

/// Fewest moves first, then fewest tries.
List<BoardEntry> rankDay(List<FriendResult> friends, {BoardEntry? me}) {
  final rows = [for (final f in friends) BoardEntry(f.name, f.moves, f.attempts, f.streak, path: f.path), ?me];
  rows.sort((a, b) {
    final m = a.moves.compareTo(b.moves);
    if (m != 0) return m;
    final t = a.attempts.compareTo(b.attempts);
    if (t != 0) return t;
    return (a.isMe ? 0 : 1).compareTo(b.isMe ? 0 : 1);
  });
  return rows;
}

/// A named group of friends (family, the office, a book club) with its own
/// board and weekly league. Kept on each phone: joining is a link
/// (`?join=id~name~inviter`), and members show up once they share a
/// result, which carries their group ids.
class Group {
  final String id;
  final String name;
  final List<String> members;
  const Group(this.id, this.name, this.members);

  static bool validId(String id) => RegExp(r'^[0-9a-z]{6}$').hasMatch(id);

  bool has(String member) => members.any((m) => m.toLowerCase() == member.toLowerCase());

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'm': members};
  static Group fromJson(Map<String, dynamic> j) =>
      Group(j['id'] as String, j['n'] as String, List.unmodifiable((j['m'] as List).cast<String>()));

  /// The invite, as the `join` link parameter.
  String invite(String inviter) =>
      '$id~${Uri.encodeComponent(name)}${inviter.isEmpty ? '' : '~${Uri.encodeComponent(inviter)}'}';

  /// (group, inviter) from a `join` parameter, or null.
  static (Group, String)? decodeInvite(String? raw) {
    if (raw == null) return null;
    final parts = raw.split('~');
    if (parts.length < 2 || !validId(parts[0])) return null;
    try {
      final name = cleanGroupName(Uri.decodeComponent(parts[1]));
      final inviter = parts.length > 2 ? cleanName(Uri.decodeComponent(parts[2])) : '';
      if (name.isEmpty) return null;
      return (Group(parts[0], name, [if (inviter.isNotEmpty) inviter]), inviter);
    } catch (_) {
      return null;
    }
  }
}

String cleanGroupName(String raw) {
  final s = cleanName(raw.length > 40 ? raw.substring(0, 40) : raw);
  return s.length > 20 ? s.substring(0, 20).trim() : s;
}

class Groups {
  final Storage storage;
  Groups(this.storage);

  static const max = 8;

  /// A fresh list each time, decoded only when the saved text changed.
  List<Group> get all {
    final raw = storage.groupsRaw;
    if (raw == null) return [];
    if (!identical(raw, _raw) && raw != _raw) {
      try {
        _all = (jsonDecode(raw) as List).map((e) => Group.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        _all = const [];
      }
      _raw = raw;
    }
    return List.of(_all);
  }

  String? _raw;
  List<Group> _all = const [];

  List<String> get ids => [for (final g in all) g.id];

  Group? byId(String id) {
    for (final g in all) {
      if (g.id == id) return g;
    }
    return null;
  }

  Future<void> _save(List<Group> list) => storage.setGroupsRaw(jsonEncode([for (final g in list) g.toJson()]));

  Future<Group?> create(String name, {math.Random? random}) async {
    final clean = cleanGroupName(name);
    final list = all;
    if (clean.isEmpty || list.length >= max) return null;
    final rnd = random ?? math.Random.secure();
    const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
    final id = List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join();
    final g = Group(id, clean, const []);
    await _save(list..add(g));
    return g;
  }

  /// Joins from an invite. Already in it: adds the inviter. Returns false
  /// when there's no room for another group.
  Future<bool> join(Group invite) async {
    final list = all;
    final i = list.indexWhere((g) => g.id == invite.id);
    if (i >= 0) {
      for (final m in invite.members) {
        await addMember(invite.id, m);
      }
      return true;
    }
    if (list.length >= max) return false;
    final me = storage.myName.toLowerCase();
    await _save(list..add(Group(invite.id, invite.name, [...invite.members.where((m) => m.toLowerCase() != me)])));
    return true;
  }

  Future<void> addMember(String id, String name) async {
    if (name.isEmpty || name.toLowerCase() == storage.myName.toLowerCase()) return;
    final list = all;
    final i = list.indexWhere((g) => g.id == id);
    if (i < 0 || list[i].has(name)) return;
    list[i] = Group(id, list[i].name, [...list[i].members, name]);
    await _save(list);
  }

  Future<void> setMembers(String id, List<String> members) async {
    final list = all;
    final i = list.indexWhere((g) => g.id == id);
    if (i < 0) return;
    list[i] = Group(id, list[i].name, members);
    await _save(list);
  }

  Future<void> leave(String id) => _save(all..removeWhere((g) => g.id == id));

  /// A friend's result names their groups: put them on the boards of the
  /// ones you share.
  Future<void> noteResult(FriendResult r) async {
    for (final id in r.groups) {
      await addMember(id, r.name);
    }
  }
}
