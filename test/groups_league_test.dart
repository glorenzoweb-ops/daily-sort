import 'dart:math' as math;

import 'package:daily_sort/game/board.dart';
import 'package:daily_sort/game/daily.dart';
import 'package:daily_sort/game/game_controller.dart';
import 'package:daily_sort/services/friends.dart';
import 'package:daily_sort/services/gallery.dart';
import 'package:daily_sort/services/league.dart';
import 'package:daily_sort/services/puzzles.dart';
import 'package:daily_sort/services/storage.dart';
import 'package:daily_sort/ui/palette.dart';
import 'package:daily_sort/services/reactions.dart';
import 'package:daily_sort/services/premium.dart';
import 'package:daily_sort/ui/archive.dart';
import 'package:daily_sort/ui/social.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String encodeBoard(DailyPuzzle p) => p.start.tubes.map((t) => t.join()).join('|');

Future<Storage> fresh([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return Storage.open();
}

void main() {
  test('a result link carries group ids, and older links still read', () {
    const r = FriendResult(name: 'Ana', number: 10, moves: 12, path: [Move(0, 1)], groups: ['abc123', 'zz9900']);
    final back = FriendResult.decode(r.encode())!;
    expect(back.groups, ['abc123', 'zz9900']);
    expect(back.name, 'Ana');
    expect(FriendResult.decode('10-12-1-0-Ana')!.groups, isEmpty);
    expect(FriendResult.decode('10-12-1-0-Ana!bad')!.groups, isEmpty);
  });

  test('joining from an invite, and members arriving with their results', () async {
    final s = await fresh();
    await s.setMyName('Me');
    final groups = Groups(s);
    final made = await groups.create('Family', random: math.Random(1));
    final (invite, inviter) = Group.decodeInvite(made!.invite('Ana'))!;
    expect((invite.name, inviter), ('Family', 'Ana'));

    final s2 = await fresh();
    final g2 = Groups(s2);
    expect(await g2.join(invite), isTrue);
    expect(g2.byId(made.id)!.members, ['Ana']);
    await g2.noteResult(FriendResult(name: 'Bo', number: 3, moves: 9, groups: [made.id, 'other1']));
    expect(g2.byId(made.id)!.members, ['Ana', 'Bo']);
    expect(Group.decodeInvite('nope'), isNull);
  });

  test('the weekly league adds up stars Monday to Sunday', () async {
    // Puzzle #4 is Monday Nov 23 2026.
    expect(dayForNumber(4).weekday, DateTime.monday);
    final s = await fresh();
    for (final n in [4, 5, 6]) {
      await s.setPar(n, 10);
    }
    await s.saveDay(4, DayRecord(solved: true, solvedMoves: 10, par: 10)); // 3 stars
    await s.saveDay(5, DayRecord(solved: true, solvedMoves: 11, par: 10)); // 2 stars
    final friends = Friends(s);
    await friends.add(const FriendResult(name: 'Ana', number: 4, moves: 10), today: 6);
    await friends.add(const FriendResult(name: 'Ana', number: 5, moves: 10), today: 6);
    await friends.add(const FriendResult(name: 'Ana', number: 6, moves: 13), today: 6);
    final rows = await League(s, friends).week(6);
    expect(rows.map((r) => (r.isMe ? 'me' : r.name, r.stars)).toList(), [('Ana', 7), ('me', 5)]);
    expect(rows.last.days, [3, 2, 0, null, null, null, null]);

    // A group only counts its members.
    const g = Group('abc123', 'Work', []);
    final only = await League(s, friends).week(6, group: g);
    expect(only.single.isMe, isTrue);
  });

  test('paintings survive as short text', () {
    const pours = [PourInfo(Move(0, 2), 3, 2, 1, false), PourInfo(Move(11, 4), 5, 1, 3, true)];
    final back = decodeArt(encodeArt(7, pours))!;
    expect(back.tubeCount, 7);
    expect(
      [for (final p in back.pours) (p.move.from, p.move.to, p.color, p.count, p.destSlot, p.completedTube)],
      [(0, 2, 3, 2, 1, false), (11, 4, 5, 1, 3, true)],
    );
    expect(decodeArt('x'), isNull);
  });

  test('a solve saves its painting, and older solves are painted again', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final s = await fresh();
      final p = puzzleForDay(dayForNumber(2));
      final g = GameController(p, s);
      for (final m in p.solution) {
        g.tap(m.from);
        g.tap(m.to);
      }
      final gallery = Gallery(s, Puzzles(s));
      expect(gallery.saved(2)!.pours.length, p.solution.length);

      // As if solved before the gallery existed.
      await s.setArt(2, '');
      final again = await gallery.load(2);
      expect(again!.pours.length, p.solution.length);
      expect(s.par(2), p.par);
    });
  });

  test('true black only applies in dark mode', () {
    Palette.dark = true;
    Palette.black = true;
    expect(Palette.background.toARGB32(), 0xFF000000);
    Palette.dark = false;
    expect(Palette.background.toARGB32(), isNot(0xFF000000));
    Palette.black = false;
  });

  testWidgets('the friends sheet shows a group, and its week, on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 1400));
    late Storage s;
    late Groups groups;
    late Friends friends;
    await tester.runAsync(() async {
      s = await fresh();
      groups = Groups(s);
      friends = Friends(s);
      final g = await groups.create('Family');
      await groups.addMember(g!.id, 'Ana');
      await friends.add(const FriendResult(name: 'Ana', number: 6, moves: 11), today: 6);
      await friends.add(const FriendResult(name: 'Bo', number: 6, moves: 12), today: 6);
      await s.setPar(4, 10);
      await s.setPar(5, 10);
      await s.setPar(6, 10);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FriendsSheet(
              storage: s,
              friends: friends,
              today: 6,
              me: null,
              onInvite: () async {},
              reactions: Reactions(s),
              onReact: (_, _) async {},
              groups: groups,
              league: League(s, friends),
              onInviteGroup: (_) async {},
              onPasteLink: () async => null,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bo'), findsOneWidget);
    await tester.tap(find.text('Family'));
    await tester.pump();
    expect(find.text('Bo'), findsNothing);
    expect(find.text('Leave'), findsOneWidget);
    await tester.tap(find.text('This week'));
    for (var i = 0; i < 5 && find.text('Your week').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('Your week'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('My puzzles shows paintings and counts the days to fill', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 2400));
    late Storage s;
    await tester.runAsync(() async {
      s = await fresh();
      const pours = [PourInfo(Move(0, 2), 3, 2, 1, false)];
      await s.saveDay(5, DayRecord(solved: true, solvedMoves: 10, par: 10, moves: const [Move(0, 2)]));
      await s.setArt(5, encodeArt(6, pours));
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArchiveSheet(
              today: 6,
              storage: s,
              premium: ComingSoonPremium(),
              gallery: Gallery(s, Puzzles(s)),
              onPick: (_) {},
              onUnlock: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('My puzzles'), findsOneWidget);
    expect(find.text('1 painting · 4 days to fill'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  test('saved days come back as fresh copies, and see new saves', () async {
    final s = await fresh();
    await s.saveDay(3, DayRecord(attempts: 2));
    s.day(3)!.attempts = 9; // changing a copy changes nothing saved
    expect(s.day(3)!.attempts, 2);
    await s.saveDay(3, DayRecord(attempts: 4));
    expect(s.day(3)!.attempts, 4);
  });

  testWidgets('a hint can be worked out in the background', (tester) async {
    await tester.runAsync(() async {
      final s = await fresh();
      final p = puzzleForDay(dayForNumber(2));
      final g = GameController(p, s);
      expect(await g.findHintInBackground(), isTrue);
      expect(g.hint, isNotNull);
      expect(g.hintUndo, 0);
    });
  });

  test('Unwind levels: Easy has 3 colors, Hard 5, Medium is the old mix', () {
    for (var seed = 1; seed <= 6; seed++) {
      final easy = practicePuzzle(seed * 31, level: UnwindLevel.easy);
      final hard = practicePuzzle(seed * 31, level: UnwindLevel.hard);
      expect(easy.spec.colors, 3);
      expect(hard.spec.colors, 5);
      expect(easy.par, inInclusiveRange(1, 8));
      // Medium (the default) gives exactly the puzzles it always did, so the
      // advent calendar doesn't change.
      expect(encodeBoard(practicePuzzle(seed * 31)), encodeBoard(practicePuzzle(seed * 31, level: UnwindLevel.medium)));
    }
  });

  test('the Unwind level is saved, and prefetching follows it', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final s = await fresh();
      final ps = Puzzles(s);
      expect(ps.level, UnwindLevel.medium);
      ps.prefetchUnwind();
      await s.setUnwindLevel('easy');
      expect((await ps.unwind()).spec.colors, 3);
    });
  });
}
