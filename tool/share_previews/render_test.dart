// Renders the share cards to PNG files for the platform previews.
//   SHARE_OUT=/tmp/out flutter test tool/share_previews/render_test.dart
// Then run: node tool/share_previews/mockups.mjs /tmp/out
import 'dart:io';

import 'package:daily_sort/game/daily.dart';
import 'package:daily_sort/game/game_controller.dart';
import 'package:daily_sort/services/share.dart';
import 'package:daily_sort/services/storage.dart';
import 'package:daily_sort/ui/share_cards.dart';
import 'package:daily_sort/ui/sheets.dart' show dayLabel;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File('assets/google_fonts/$f').readAsBytesSync())));
  }
  await l.load();
}

void main() {
  final out = Platform.environment['SHARE_OUT'];
  testWidgets('render share cards', (tester) async {
    await tester.runAsync(() async {
      await _font('Fredoka', ['Fredoka-Bold.ttf']);
      await _font('Nunito', [
        'Nunito-Regular.ttf',
        'Nunito-SemiBold.ttf',
        'Nunito-Bold.ttf',
        'Nunito-ExtraBold.ttf',
        'Nunito-Black.ttf',
      ]);
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      final s = await Storage.open();
      for (final (day, streak) in [(DateTime(2026, 11, 26), 3), (DateTime(2026, 11, 29), 12)]) {
        final p = puzzleForDay(day);
        final g = GameController(p, s);
        for (final m in p.solution) {
          g.tap(m.from);
          g.tap(m.to);
        }
        final d = ShareCardData(
          number: p.number,
          dayLabel: dayLabel(p.day),
          moves: g.movesUsed,
          par: p.par,
          stars: g.stars,
          streak: streak,
          pours: g.pours,
          tubeCount: p.start.tubeCount,
          solved: [for (final t in g.board.tubes) List.of(t)],
        );
        Directory(out!).createSync(recursive: true);
        File('$out/story-${p.number}.png').writeAsBytesSync(await renderShareCard(d, format: ShareFormat.story));
        File('$out/chat-${p.number}.png').writeAsBytesSync(await renderShareCard(d));
        if (streak == 3) {
          File('$out/og.png').writeAsBytesSync(await renderLinkCard(d));
        }
        File('$out/caption-${p.number}.txt').writeAsStringSync(
          buildShareText(
            puzzle: p,
            moves: g.movesUsed,
            stars: g.stars,
            attempts: 1,
            moveColors: g.moveColors,
            streak: streak,
            link: resultLink('${p.number}-${g.movesUsed}-1-$streak-Sam~a1b2c3'),
          ),
        );
      }
    });
  }, skip: out == null);
}
