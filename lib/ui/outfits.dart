import 'package:material_ui/material_ui.dart';

/// Little outfits the ball buddies wear, earned by reaching a streak
/// (the best streak ever counts, so a lost streak never takes one away).
/// Free, only for looks.
enum Outfit {
  none('No outfit', 0),
  scarf('Cozy scarf', 7),
  beanie('Knitted beanie', 30),
  crown('Golden crown', 100);

  const Outfit(this.label, this.days);
  final String label;

  /// The streak that earns it.
  final int days;

  bool earned(int bestStreak) => bestStreak >= days;

  /// What the buddies wear now (set at launch and from the Extras sheet).
  static Outfit current = Outfit.none;

  static Outfit byName(String name) => Outfit.values.asNameMap()[name] ?? Outfit.none;

  /// The newest outfit a streak of exactly [days] unlocks, if any.
  static Outfit? unlockedAt(int days) {
    for (final o in Outfit.values) {
      if (o != Outfit.none && o.days == days) return o;
    }
    return null;
  }

  /// Draws the outfit on a ball of radius [r] centered at the origin.
  void paint(Canvas c, double r) {
    switch (this) {
      case Outfit.none:
        return;
      case Outfit.scarf:
        _scarf(c, r);
      case Outfit.beanie:
        _beanie(c, r);
      case Outfit.crown:
        _crown(c, r);
    }
  }
}

const _ink = Color(0x33000000);

void _scarf(Canvas c, double r) {
  const wool = Color(0xFFE2574C), stripe = Color(0xFFFFF3E0);
  // A band hugging the lower part of the ball.
  final band = Path()
    ..moveTo(-r * 0.92, r * 0.42)
    ..quadraticBezierTo(0, r * 0.78, r * 0.92, r * 0.42)
    ..lineTo(r * 0.84, r * 0.66)
    ..quadraticBezierTo(0, r * 1.02, -r * 0.84, r * 0.66)
    ..close();
  c.drawPath(band, Paint()..color = wool);
  final s = Paint()
    ..color = stripe
    ..strokeWidth = r * 0.07
    ..strokeCap = StrokeCap.round;
  for (final x in [-0.5, 0.0, 0.5]) {
    final y = r * (0.6 + 0.2 * (1 - (x * x * 4)).clamp(0.0, 1.0));
    c.drawLine(Offset(x * r - r * 0.05, y - r * 0.12), Offset(x * r + r * 0.05, y + r * 0.08), s);
  }
  // The dangling end.
  final tail = RRect.fromRectAndRadius(Rect.fromLTWH(r * 0.38, r * 0.62, r * 0.3, r * 0.55), Radius.circular(r * 0.08));
  c.drawRRect(tail, Paint()..color = Color.lerp(wool, Colors.black, 0.08)!);
  c.drawLine(Offset(r * 0.42, r * 1.0), Offset(r * 0.64, r * 1.0), s);
  c.drawPath(
    band,
    Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03,
  );
}

void _beanie(Canvas c, double r) {
  const knit = Color(0xFF3F7CAC), cuff = Color(0xFFFFF3E0);
  final dome = Path()
    ..moveTo(-r * 0.78, -r * 0.62)
    ..quadraticBezierTo(-r * 0.7, -r * 1.42, 0, -r * 1.45)
    ..quadraticBezierTo(r * 0.7, -r * 1.42, r * 0.78, -r * 0.62)
    ..close();
  c.drawPath(dome, Paint()..color = knit);
  final rib = Paint()
    ..color = Color.lerp(knit, Colors.black, 0.18)!
    ..strokeWidth = r * 0.04
    ..strokeCap = StrokeCap.round;
  for (final x in [-0.4, 0.0, 0.4]) {
    c.drawLine(Offset(x * r, -r * 0.7), Offset(x * r * 0.7, -r * 1.3), rib);
  }
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTRB(-r * 0.86, -r * 0.78, r * 0.86, -r * 0.52), Radius.circular(r * 0.12)),
    Paint()..color = cuff,
  );
  c.drawCircle(Offset(0, -r * 1.5), r * 0.2, Paint()..color = cuff);
}

void _crown(Canvas c, double r) {
  const gold = Color(0xFFFFC23F), deep = Color(0xFFE0A21F);
  c.save();
  c.translate(r * 0.12, -r * 0.92);
  c.rotate(0.18);
  final w = r * 0.62, h = r * 0.46;
  final crown = Path()..moveTo(-w, 0);
  for (var k = 0; k < 3; k++) {
    final x0 = -w + k * (2 * w / 3);
    crown
      ..lineTo(x0 + w / 3, -h)
      ..lineTo(x0 + 2 * w / 3, -h * 0.35);
  }
  crown
    ..lineTo(w, 0)
    ..close();
  c.drawPath(
    crown,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [gold, deep],
      ).createShader(Rect.fromLTRB(-w, -h, w, 0)),
  );
  c.drawRect(Rect.fromLTRB(-w, -h * 0.18, w, h * 0.12), Paint()..color = deep);
  for (var k = 0; k < 3; k++) {
    final x = -w + w / 3 + k * (2 * w / 3);
    c.drawCircle(Offset(x, -h), r * 0.07, Paint()..color = const Color(0xFFFF6F91));
  }
  c.drawCircle(Offset.zero.translate(0, -h * 0.03), r * 0.06, Paint()..color = const Color(0xFF6FD3FF));
  c.restore();
}
