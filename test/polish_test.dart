import 'package:daily_sort/main.dart' show bundledWeights;
import 'package:daily_sort/services/storage.dart';
import 'package:daily_sort/ui/streak.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('stats are decoded once but every read is a fresh copy', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await Storage.open();
    await s.saveStats(Stats(streak: 3, solved: 5));
    final a = s.stats..streak = 99;
    expect(a.streak, 99);
    expect(s.stats.streak, 3);
    await s.saveStats(Stats(streak: 4, solved: 6));
    expect(s.stats.streak, 4);
  });

  test('medium text weights use a bundled weight', () {
    final t = bundledWeights(const TextTheme(labelLarge: TextStyle(fontWeight: FontWeight.w500)));
    expect(t.labelLarge!.fontWeight, FontWeight.w600);
  });

  testWidgets('the flame shows a plain count, never a second "Start" button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: StreakFlame(streak: 0, litToday: false, freezes: 0, onTap: () {})),
        ),
      ),
    );
    // Home hides the flame until the first solve, so 0 here means a streak
    // that ended.
    expect(find.text('Start'), findsNothing);
    // Let the bundled fonts finish loading before the test ends.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump();
  });
}
