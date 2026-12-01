import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import 'palette.dart';
import 'solve_art.dart';
import 'styles.dart';

/// What every share card shows.
class ShareCardData {
  final int number; // 0 for Unwind
  final String dayLabel;
  final int moves, par, stars, streak;
  final List<PourInfo> pours;
  final int tubeCount;

  /// The solved board, one list of colors per tube (bottom first).
  final List<List<int>> solved;

  /// Font families (null: 'Fredoka' and 'Nunito').
  final String? displayFont, bodyFont;
  const ShareCardData({
    required this.number,
    required this.dayLabel,
    required this.moves,
    required this.par,
    required this.stars,
    required this.streak,
    required this.pours,
    required this.tubeCount,
    required this.solved,
    this.displayFont,
    this.bodyFont,
  });

  String get title => number == 0 ? 'Daily Sort · Unwind' : 'Daily Sort #$number';
}

/// Where a share card is meant to be seen.
enum ShareFormat {
  /// 1080x1350 (4:5): the largest portrait picture WhatsApp and iMessage show
  /// whole in a chat, so nothing is cropped and the text stays readable at
  /// bubble size.
  chat(Size(1080, 1350)),

  /// 1080x1920 (9:16) for Instagram, WhatsApp and TikTok stories. Everything
  /// that matters sits between y 250 and y 1670, clear of the story's own
  /// header and reply bar.
  story(Size(1080, 1920));

  final Size size;
  const ShareFormat(this.size);
}

/// A solve as a PNG: "Sorted in N!", the stars, the painting in a glowing
/// window, the sorted marbles on their shelf, and a challenge.
Future<Uint8List> renderShareCard(ShareCardData d, {ShareFormat format = ShareFormat.chat}) async {
  final size = format.size;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Offset.zero & size);
  switch (format) {
    case ShareFormat.chat:
      _chat(c, size, d);
    case ShareFormat.story:
      _story(c, size, d);
  }
  final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bytes!.buffer.asUint8List();
}

// ---------------------------------------------------------------- helpers

/// Font families; the app passes the bundled Google Fonts names.
String _display = 'Fredoka', _body = 'Nunito';

double _text(
  Canvas c,
  String s,
  Offset at,
  double size,
  Color color, {
  String? family,
  FontWeight weight = FontWeight.w800,
  double maxWidth = 960,
  TextAlign align = TextAlign.center,
  double spacing = 0,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontSize: size,
        color: color,
        fontWeight: weight,
        fontFamily: family ?? _body,
        letterSpacing: spacing,
        height: 1.1,
      ),
    ),
    textDirection: TextDirection.ltr,
    textAlign: align,
  )..layout(maxWidth: maxWidth);
  final dx = switch (align) {
    TextAlign.center => at.dx - tp.width / 2,
    TextAlign.right => at.dx - tp.width,
    _ => at.dx,
  };
  tp.paint(c, Offset(dx, at.dy));
  return tp.height;
}

void _star(Canvas c, Offset at, double r, Color color) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final rr = i.isEven ? r : r * 0.5;
    final p = at + Offset(math.cos(a), math.sin(a)) * rr;
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  path.close();
  c.drawPath(
    path,
    Paint()
      ..color = color
      ..strokeJoin = StrokeJoin.round,
  );
  c.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.18
      ..strokeJoin = StrokeJoin.round,
  );
}

void _stars(Canvas c, Offset center, double r, int stars, {Color off = const Color(0xFFE6DDCC)}) {
  for (var i = 0; i < 3; i++) {
    _star(c, center + Offset((i - 1) * r * 2.5, 0), r, i < stars ? Palette.gold : off);
  }
}

/// A glossy marble with a happy face.
void _ball(Canvas c, Offset at, double r, Color color, {bool face = true}) {
  c.drawCircle(at + Offset(0, r * 0.12), r, Paint()..color = const Color(0x22000000));
  c.drawCircle(
    at,
    r,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.45),
        radius: 1.1,
        colors: [Color.lerp(color, Colors.white, 0.35)!, color, Color.lerp(color, Colors.black, 0.18)!],
        stops: const [0, 0.55, 1],
      ).createShader(Rect.fromCircle(center: at, radius: r)),
  );
  c.drawOval(
    Rect.fromCenter(center: at + Offset(-r * 0.32, -r * 0.42), width: r * 0.62, height: r * 0.34),
    Paint()..color = Colors.white.withValues(alpha: 0.55),
  );
  if (!face) return;
  final eye = Paint()..color = const Color(0xFF241A10);
  c.drawCircle(at + Offset(-r * 0.3, r * 0.02), r * 0.11, eye);
  c.drawCircle(at + Offset(r * 0.3, r * 0.02), r * 0.11, eye);
  final smile = Path()
    ..moveTo(at.dx - r * 0.2, at.dy + r * 0.24)
    ..quadraticBezierTo(at.dx, at.dy + r * 0.44, at.dx + r * 0.2, at.dy + r * 0.24);
  c.drawPath(
    smile,
    Paint()
      ..color = const Color(0xFF241A10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.08
      ..strokeCap = StrokeCap.round,
  );
}

void _painting(Canvas c, Rect r, ShareCardData d, double progress) {
  c.save();
  c.translate(r.left, r.top);
  SolveArtPainter(pours: d.pours, tubeCount: d.tubeCount, showGuides: false, progress: progress).paint(c, r.size);
  c.restore();
}

/// One frame of the solve clip: the story card while the solve replays.
/// [atMove] moves are done and [tubes] is the board after them; [atMove]
/// null is the finished card. Returns raw RGBA pixels of [size].
Future<Uint8List> renderClipFrame(ShareCardData d, {int? atMove, List<List<int>>? tubes, required Size size}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Offset.zero & size);
  c.scale(size.width / 1080);
  _story(c, const Size(1080, 1920), d, atMove: atMove, tubes: tubes);
  final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
  final bytes = await img.toByteData();
  img.dispose();
  return bytes!.buffer.asUint8List();
}

// ------------------------------------------------- Shared pieces

/// The evening sky with a few stars in its upper part.
void _sky(Canvas c, Size s, ShareCardData d, {required double starsTo, int count = 46}) {
  c.drawRect(
    Offset.zero & s,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A2D5C), Color(0xFF6C5CA8), Color(0xFFF2A07B), Color(0xFFFFD9A8)],
        stops: [0, 0.38, 0.72, 1],
      ).createShader(Offset.zero & s),
  );
  final r = math.Random(d.number + 3);
  for (var i = 0; i < count; i++) {
    final p = Offset(r.nextDouble() * s.width, r.nextDouble() * starsTo);
    c.drawCircle(
      p,
      1.5 + r.nextDouble() * 2.5,
      Paint()..color = Colors.white.withValues(alpha: 0.35 + r.nextDouble() * 0.5),
    );
  }
}

/// The painting in a glowing round window of [radius] around [center].
void _window(Canvas c, Offset center, double radius, ShareCardData d, double progress) {
  c.drawCircle(
    center,
    radius * 1.11,
    Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.15),
  );
  c.drawCircle(center, radius, Paint()..color = const Color(0xFFFFFAF2));
  c.save();
  c.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius * 0.97)));
  _painting(c, Rect.fromCircle(center: center, radius: radius * 1.074), d, progress);
  c.restore();
}

/// The tubes standing on a wooden shelf whose top is at [shelfY]. The
/// marbles shrink so the tallest tube fits in [height].
void _shelf(
  Canvas c,
  double w,
  double shelfY,
  double height,
  List<List<int>> shelf,
  ShareCardData d, {
  double maxBall = 34,
  double maxGap = 150,
}) {
  final n = shelf.length;
  final cap = d.solved.fold<int>(0, (m, t) => math.max(m, t.length)).clamp(3, 6);
  final ballR = math.min(maxBall, (height - 40) / (cap * 2.1));
  final tubeW = ballR * 2.8;
  final gap = math.min(maxGap, (w - 160) / n);
  final x0 = w / 2 - gap * (n - 1) / 2;
  for (var i = 0; i < n; i++) {
    final x = x0 + gap * i;
    final tube = RRect.fromRectAndCorners(
      Rect.fromLTWH(x - tubeW / 2, shelfY - cap * ballR * 2.1 - 40, tubeW, cap * ballR * 2.1 + 40),
      bottomLeft: Radius.circular(tubeW / 2),
      bottomRight: Radius.circular(tubeW / 2),
      topLeft: const Radius.circular(Radii.small),
      topRight: const Radius.circular(Radii.small),
    );
    c.drawRRect(tube, Paint()..color = Colors.white.withValues(alpha: 0.22));
    for (var k = 0; k < shelf[i].length; k++) {
      _ball(
        c,
        Offset(x, shelfY - ballR * 1.3 - k * ballR * 2.1),
        ballR,
        Palette.balls[shelf[i][k] % Palette.balls.length],
      );
    }
    c.drawRRect(
      tube,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }
  final left = x0 - gap / 2 - 10, right = x0 + gap * (n - 1) + gap / 2 + 10;
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTRB(left, shelfY, right, shelfY + 26), const Radius.circular(Radii.medium)),
    Paint()..color = const Color(0xFF9A6A3E),
  );
}

/// "par 10 · 3-day streak", or the day when there is no streak to show.
String _sub(ShareCardData d) => d.streak > 1 ? 'par ${d.par} · ${d.streak}-day streak' : 'par ${d.par} · ${d.dayLabel}';

void _fonts(ShareCardData d) {
  _display = d.displayFont ?? 'Fredoka';
  _body = d.bodyFont ?? 'Nunito';
}

// ------------------------------------------------- The chat card

/// 4:5, made to be read at chat-bubble size (about a quarter of its pixels):
/// the headline and stars big, the painting as the picture, and the
/// challenge at the bottom where the caption follows.
void _chat(Canvas c, Size s, ShareCardData d) {
  _fonts(d);
  final w = s.width;
  _sky(c, s, d, starsTo: s.height * 0.4, count: 34);
  _text(
    c,
    d.number == 0 ? 'Daily Sort · Unwind' : 'Daily Sort #${d.number} · ${d.dayLabel}',
    Offset(w / 2, 64),
    46,
    Colors.white.withValues(alpha: 0.88),
    weight: FontWeight.w900,
  );
  _text(c, 'Sorted in ${d.moves}!', Offset(w / 2, 118), 144, Colors.white, family: _display, weight: FontWeight.w700);
  _stars(c, Offset(w / 2, 340), 46, d.stars, off: Colors.white.withValues(alpha: 0.25));
  _text(c, _sub(d), Offset(w / 2, 404), 50, Colors.white);

  _window(c, const Offset(540, 728), 238, d, 1);
  _shelf(c, w, 1172, 190, d.solved, d, maxBall: 24, maxGap: 118);

  _text(
    c,
    'Can you beat me?',
    Offset(w / 2, 1214),
    72,
    const Color(0xFF4A2E1A),
    family: _display,
    weight: FontWeight.w700,
  );
}

// ------------------------------------------------- The story card

void _story(Canvas c, Size s, ShareCardData d, {int? atMove, List<List<int>>? tubes}) {
  final done = atMove == null;
  final w = s.width;
  _fonts(d);
  _sky(c, s, d, starsTo: s.height * 0.42);

  // Stories put their progress bar and the poster's name in the top ~250 px
  // and the reply bar in the bottom ~250 px: keep both clear.
  _text(c, d.title, Offset(w / 2, 282), 46, Colors.white.withValues(alpha: 0.88), weight: FontWeight.w900);
  _text(
    c,
    done ? 'Sorted in ${d.moves}!' : 'Move $atMove',
    Offset(w / 2, 342),
    124,
    Colors.white,
    family: _display,
    weight: FontWeight.w700,
  );
  _stars(c, Offset(w / 2, 560), 42, done ? d.stars : 0, off: Colors.white.withValues(alpha: 0.25));
  _text(c, _sub(d), Offset(w / 2, 628), 42, Colors.white.withValues(alpha: 0.92));

  _window(c, const Offset(540, 960), 250, d, done || d.pours.isEmpty ? 1 : (atMove / d.pours.length).clamp(0.0, 1.0));
  _shelf(c, w, 1500, 250, tubes ?? d.solved, d, maxBall: 32, maxGap: 140);

  _text(
    c,
    'Can you beat me?',
    Offset(w / 2, 1548),
    64,
    const Color(0xFF4A2E1A),
    family: _display,
    weight: FontWeight.w700,
  );
  _text(c, 'One puzzle a day, the same for everyone', Offset(w / 2, 1630), 34, const Color(0xFF6B4A33));
}

// ------------------------------------------------- The link preview

/// The 1200x630 picture chat apps show under a shared Daily Sort link
/// (web/og.png). Made once by tool/share_previews, not in the app.
Future<Uint8List> renderLinkCard(ShareCardData d) async {
  const s = Size(1200, 630);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Offset.zero & s);
  _fonts(d);
  _sky(c, s, d, starsTo: s.height * 0.6, count: 30);
  _text(
    c,
    'Daily Sort',
    const Offset(90, 150),
    128,
    Colors.white,
    family: _display,
    weight: FontWeight.w700,
    align: TextAlign.left,
  );
  _text(
    c,
    'One color puzzle a day,\nthe same for everyone.',
    const Offset(94, 310),
    50,
    Colors.white.withValues(alpha: 0.95),
    align: TextAlign.left,
    maxWidth: 620,
  );
  _text(
    c,
    'Can you beat me?',
    const Offset(94, 470),
    58,
    const Color(0xFF4A2E1A),
    family: _display,
    weight: FontWeight.w700,
    align: TextAlign.left,
  );
  _window(c, const Offset(930, 315), 215, d, 1);
  final img = await rec.endRecording().toImage(s.width.toInt(), s.height.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bytes!.buffer.asUint8List();
}
