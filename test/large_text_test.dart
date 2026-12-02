import 'package:daily_sort/main.dart';
import 'package:daily_sort/services/premium.dart';
import 'package:daily_sort/services/storage.dart';
import 'package:daily_sort/ui/appearance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the biggest iPhone text size fits an iPhone SE, on every main screen', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(750, 1334); // iPhone SE
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 3; // clamped to maxTextScale
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    SharedPreferences.setMockInitialValues({'seenHowTo': true, 'askedName': true, 'offeredReminder': true});
    final storage = await Storage.open();
    await tester.pumpWidget(
      DailySortApp(storage: storage, premium: FakeStorePremium(), appearance: Appearance(storage)),
    );
    await settle(tester);
    final scale = MediaQuery.of(tester.element(find.text('Play'))).textScaler.scale(10) / 10;
    expect(scale, maxTextScale);

    // Every sheet on the home screen, one after another. An overflow fails
    // the test by itself.
    for (final name in ['Settings', 'Extras', 'Stats', 'How to', 'My puzzles']) {
      await tester.tap(find.text(name).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: name);
      // Tall sheets reach the top at this text size, so close it like the
      // system back gesture does.
      await tester.binding.handlePopRoute();
      await settle(tester);
    }

    await tester.tap(find.text('Play'));
    await settle(tester);
    expect(find.text('DAILY SORT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon buttons on the game screen have spoken labels and 44 pt targets', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    final storage = await Storage.open();
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      DailySortApp(storage: storage, premium: FakeStorePremium(), appearance: Appearance(storage)),
    );
    await settle(tester);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await tester.tap(find.text('Play'));
    await settle(tester);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    handle.dispose();
  });
}
