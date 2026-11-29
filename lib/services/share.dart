import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../game/daily.dart';
import 'storage.dart';
import '../ui/palette.dart';

/// Public URL of the web build. Change after you pick a custom domain.
const String shareUrl = 'https://glorenzoweb-ops.github.io/daily-sort/';

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1:
      return '${n}st';
    case 2:
      return '${n}nd';
    case 3:
      return '${n}rd';
    default:
      return '${n}th';
  }
}

/// Wordle-style result. Spoiler-free: shows which color you moved each turn,
/// not where.
///
/// Daily Sort #1 ⭐⭐⭐
/// 10/12 moves · par 10 · 1st try
/// 🟥🟦🟦🟨🟩
/// 🟥🟨🟩🟦🟥
String buildShareText({
  required DailyPuzzle puzzle,
  required int moves,
  required int stars,
  required int attempts,
  required List<int> moveColors,
  int streak = 0,
  int hints = 0,
  String? link,
  bool plain = false,
}) {
  if (plain) {
    return buildPlainShareText(
      puzzle: puzzle,
      moves: moves,
      stars: stars,
      attempts: attempts,
      streak: streak,
      hints: hints,
      link: link,
    );
  }
  final b = StringBuffer()
    ..writeln('Daily Sort #${puzzle.number} ${'⭐' * stars}${'☆' * (3 - stars)}')
    ..write('$moves/${puzzle.moveLimit} moves · par ${puzzle.par}');
  b.write(' · ${attempts == 1 ? '1st try' : '${ordinal(attempts)} try'}');
  if (streak >= 2) b.write(' · 🔥$streak');
  if (hints > 0) b.write(' · 💡$hints');
  b.writeln();
  for (var i = 0; i < moveColors.length; i++) {
    b.write(Palette.emoji[moveColors[i] % Palette.emoji.length]);
    if (i % 5 == 4 && i != moveColors.length - 1) b.writeln();
  }
  b
    ..writeln()
    ..write(link == null ? shareUrl : 'Can you beat me? $link');
  return b.toString();
}

/// The same result in words, with no emoji: screen readers read emoji
/// squares one by one ("red square, blue square…").
///
/// Daily Sort #1: 3 of 3 stars.
/// Solved in 10 moves, par 10, first try.
String buildPlainShareText({
  required DailyPuzzle puzzle,
  required int moves,
  required int stars,
  required int attempts,
  int streak = 0,
  int hints = 0,
  String? link,
}) {
  final parts = [
    'Solved in $moves moves',
    'par ${puzzle.par}',
    attempts == 1 ? 'first try' : '${ordinal(attempts)} try',
    if (streak >= 2) '$streak-day streak',
    if (hints > 0) hints == 1 ? '1 hint' : '$hints hints',
  ];
  return [
    'Daily Sort #${puzzle.number}: $stars of 3 stars.',
    '${parts.join(', ')}.',
    link == null ? shareUrl : 'Can you beat me? $link',
  ].join('\n');
}

/// Whether to share in words: the player's choice, or on while a screen
/// reader runs until they pick.
bool plainShareOn(BuildContext context, Storage storage) =>
    storage.plainShare ?? MediaQuery.maybeAccessibleNavigationOf(context) ?? false;

/// The link that puts your result on a friend's board when they open it.
String resultLink(String encoded) => '$shareUrl?r=$encoded';

/// A group invite link, with your result today if you have one.
String groupLink(String invite, {String? result}) => '$shareUrl?join=$invite${result == null ? '' : '&r=$result'}';

enum ShareOutcome { shared, copied, failed }

/// Opens the native share sheet (iOS/Android/mobile web), or copies to the
/// clipboard where there is none (desktop web).
Future<ShareOutcome> shareResult(String text) async {
  try {
    // On web without the Web Share API this throws, and we fall back below.
    await SharePlus.instance.share(ShareParams(text: text, mailToFallbackEnabled: false));
    return ShareOutcome.shared;
  } catch (_) {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return ShareOutcome.copied;
    } catch (_) {
      return ShareOutcome.failed;
    }
  }
}

/// Shares the solve painting as an image, with the text result as caption.
/// Falls back to sharing text only.
Future<ShareOutcome> shareImage(Uint8List png, String fileName, String text) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png', name: fileName)],
        fileNameOverrides: [fileName],
        text: text,
        mailToFallbackEnabled: false,
        downloadFallbackEnabled: true,
      ),
    );
    return ShareOutcome.shared;
  } catch (_) {
    return shareResult(text);
  }
}

/// Shares the solve clip (an .mp4 made by SolveClip) with the result text.
Future<ShareOutcome> shareVideo(String path, String text) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'video/mp4')],
        text: text,
        mailToFallbackEnabled: false,
      ),
    );
    return ShareOutcome.shared;
  } catch (_) {
    return shareResult(text);
  }
}
