part of 'board_view.dart';

/// The pieces the board is drawn from: the glass tubes, corks, the lock,
/// and the marbles with their faces. Split from [_BoardPainter], which lays
/// out the scene and its animations.
extension _Pieces on _BoardPainter {
  /// Behind the balls: glow, the inside of the glass, and a colored light
  /// in finished tubes.
  void _tubeBack(Canvas canvas, Rect r, Color? doneColor, Color? pickyColor) {
    final rr = _BoardPainter._tubeShape(r);
    // The glass interior: cooler, darker toward the curved edges.
    final tint = pickyColor ?? const Color(0xFF9DB7CC);
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          // At night the glass stays clear: a milky white fill would read as
          // grey liquid against the dark sky.
          colors: Palette.dark
              ? [
                  tint.withValues(alpha: pickyColor != null ? 0.26 : 0.16),
                  Colors.white.withValues(alpha: 0.07),
                  Colors.white.withValues(alpha: 0.04),
                  tint.withValues(alpha: pickyColor != null ? 0.30 : 0.20),
                ]
              : [
                  tint.withValues(alpha: pickyColor != null ? 0.32 : 0.30),
                  Colors.white.withValues(alpha: 0.55),
                  Colors.white.withValues(alpha: 0.45),
                  tint.withValues(alpha: pickyColor != null ? 0.38 : 0.36),
                ],
          stops: const [0, 0.3, 0.62, 1],
        ).createShader(r),
    );
    if (doneColor != null) {
      // A finished tube fills with its color's light.
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [doneColor.withValues(alpha: 0.32), doneColor.withValues(alpha: 0.06)],
          ).createShader(r),
      );
    }
    // Back wall of the glass bottom.
    final w = r.width;
    canvas.drawArc(
      Rect.fromLTWH(r.left + w * 0.12, r.bottom - w * 0.9, w * 0.76, w * 0.8),
      0.15 * math.pi,
      0.7 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.05
        ..color = const Color(0x1A31506A),
    );
  }

  /// In front of the balls: the thick glass rim, the lip and the highlights.
  void _tubeFront(Canvas canvas, Rect r, Color? pickyColor) {
    final rr = _BoardPainter._tubeShape(r);
    final w = r.width;
    final sw = math.max(3.0, w * 0.075);
    // A faint sheen over everything inside.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.06),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(r),
    );
    // Thick rim: bright on the lit left side, deeper on the right.
    canvas.drawRRect(
      rr.deflate(sw / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..shader = LinearGradient(
          colors: pickyColor != null
              ? [Color.lerp(pickyColor, Colors.white, 0.45)!, pickyColor, Color.lerp(pickyColor, Colors.black, 0.15)!]
              : const [Color(0xFFFFFFFF), Color(0xFFD5E0E8), Color(0xFFAFC0CD)],
          stops: const [0.05, 0.5, 1],
        ).createShader(r),
    );
    // Inner edge of the glass wall: gives it thickness.
    canvas.drawRRect(
      rr.deflate(sw + 0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x2231506A),
    );
    // Long highlight on the left and a thin one on the right.
    final hl = Rect.fromLTWH(r.left + w * 0.17, r.top + w * 0.32, w * 0.1, r.height * 0.62);
    canvas.drawRRect(
      RRect.fromRectAndRadius(hl, Radius.circular(hl.width)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.85), Colors.white.withValues(alpha: 0.05)],
        ).createShader(hl),
    );
    final hl2 = Rect.fromLTWH(r.right - w * 0.24, r.top + w * 0.45, w * 0.045, r.height * 0.35);
    canvas.drawRRect(
      RRect.fromRectAndRadius(hl2, Radius.circular(hl2.width)),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
    // Caustic: light focused through the round bottom.
    canvas.drawArc(
      Rect.fromLTWH(r.left + w * 0.22, r.bottom - w * 0.62, w * 0.56, w * 0.46),
      0.2 * math.pi,
      0.6 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.04
        ..color = Colors.white.withValues(alpha: 0.6),
    );
    // The lip around the opening.
    final lip = Rect.fromCenter(center: Offset(r.center.dx, r.top + w * 0.02), width: w * 1.1, height: w * 0.24);
    canvas.drawOval(
      lip,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw * 0.9
        ..shader = LinearGradient(
          colors: pickyColor != null
              ? [Color.lerp(pickyColor, Colors.white, 0.5)!, pickyColor]
              : const [Color(0xFFFFFFFF), Color(0xFFB9C9D5)],
        ).createShader(lip),
    );
    canvas.drawArc(
      lip.deflate(sw * 0.2),
      math.pi * 1.1,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw * 0.35
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
  }

  /// A cork stopper with a colored wax seal. [drop] 0..1 animates it in.
  void _cork(Canvas canvas, Rect r, Color color, int seed) {
    final w = r.width;
    final h = w * 0.46;
    final top = r.top - h * 0.95;
    const a = 1.0;
    final body = Path()
      ..moveTo(r.center.dx - w * 0.44, top)
      ..lineTo(r.center.dx + w * 0.44, top)
      ..lineTo(r.center.dx + w * 0.34, top + h)
      ..quadraticBezierTo(r.center.dx, top + h * 1.12, r.center.dx - w * 0.34, top + h)
      ..close();
    final bounds = Rect.fromLTRB(r.center.dx - w * 0.44, top, r.center.dx + w * 0.44, top + h);
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFE8BE86).withValues(alpha: a),
            const Color(0xFFD5A266).withValues(alpha: a),
            const Color(0xFFB98447).withValues(alpha: a),
          ],
        ).createShader(bounds),
    );
    // Cork speckles.
    final rnd = math.Random(seed);
    final dot = Paint()..color = const Color(0x55835426).withValues(alpha: 0.35 * a);
    for (var k = 0; k < 7; k++) {
      canvas.drawCircle(
        Offset(bounds.left + w * (0.18 + rnd.nextDouble() * 0.52), top + h * (0.35 + rnd.nextDouble() * 0.5)),
        w * 0.025,
        dot,
      );
    }
    // Top face.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(r.center.dx, top), width: w * 0.88, height: w * 0.22),
      Paint()..color = const Color(0xFFF0CF9E).withValues(alpha: a),
    );
    // Wax seal in the tube's color.
    final seal = Offset(r.center.dx, top + h * 0.55);
    canvas.drawCircle(seal, w * 0.16, Paint()..color = Color.lerp(color, Colors.black, 0.15)!.withValues(alpha: a));
    canvas.drawCircle(seal.translate(-w * 0.03, -w * 0.03), w * 0.11, Paint()..color = color.withValues(alpha: a));
    canvas.drawCircle(
      seal.translate(-w * 0.06, -w * 0.06),
      w * 0.035,
      Paint()..color = Colors.white.withValues(alpha: 0.7 * a),
    );
  }

  /// Locked tube: frosted cover with a padlock and the moves until it opens.
  void _lockMark(Canvas canvas, Rect r, int remaining) {
    final rr = RRect.fromRectAndCorners(
      r,
      topLeft: Radius.circular(r.width * 0.12),
      topRight: Radius.circular(r.width * 0.12),
      bottomLeft: Radius.circular(r.width / 2),
      bottomRight: Radius.circular(r.width / 2),
    );
    canvas.drawRRect(rr, Paint()..color = const Color(0xB3EDE6D9));
    final c = Offset(r.center.dx, r.center.dy - r.width * 0.1);
    final s = r.width * 0.5;
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: s, height: s * 0.78),
      Radius.circular(s * 0.18),
    );
    canvas.drawArc(
      Rect.fromCenter(center: c.translate(0, -s * 0.38), width: s * 0.62, height: s * 0.7),
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.14
        ..color = Palette.navy,
    );
    canvas.drawRRect(body, Paint()..color = Palette.navy);
    final tp = TextPainter(
      text: TextSpan(
        text: '$remaining',
        style: TextStyle(color: Colors.white, fontSize: s * 0.5, fontWeight: FontWeight.w900),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  /// A ball with a face. It breathes, blinks, looks toward the tube you
  /// picked, and its expression follows its mood.
  void _buddy(Canvas canvas, Offset c, int colorIndex, double r, Mood mood, int seed, double? lookX, double jelly) {
    final phase = seed * 1.7;
    // Breathing (idle life) plus jelly wobble, anchored at the ball's bottom.
    final breath = Motion.reduced ? 0.0 : 0.025 * math.sin(time * 2.4 + phase);
    final sx = 1 - breath * 0.6 + 0.12 * jelly;
    final sy = 1 + breath - 0.12 * jelly;
    canvas.save();
    canvas.translate(c.dx, c.dy + r);
    canvas.scale(sx, sy);
    canvas.translate(0, -r);
    if (mood == Mood.cheer && !Motion.reduced) {
      // Little happy hop, each ball on its own beat.
      canvas.translate(0, -r * 0.08 * math.max(0, math.sin(time * 6 + phase)));
    }
    sprites.draw(
      canvas,
      sprites.get(
        'ball:$colorIndex:${Palette.ballsKey}:${Palette.dark}',
        Rect.fromLTRB(-r * 1.4, -r * 1.4, r * 1.4, r * 1.4),
        (c) {
          _ball(c, Offset.zero, Palette.balls[colorIndex], r);
          // Colorblind mode: a shape under the face tells the colors apart.
          if (Palette.colorblind) {
            paintBallShape(
              c,
              Offset(0, r * 0.66),
              r * 0.4,
              Palette.shapes[colorIndex % Palette.shapes.length],
              Colors.white,
              Palette.navy.withValues(alpha: 0.6),
            );
          }
        },
        sharpness: 1.4,
      ),
      Offset.zero,
    );
    _face(canvas, r, mood, phase, lookX == null ? 0 : ((lookX - c.dx) / (r * 4)).clamp(-1.0, 1.0));
    final outfit = Outfit.current;
    if (outfit != Outfit.none) {
      sprites.draw(
        canvas,
        sprites.get(
          'outfit:${outfit.name}:${r.toStringAsFixed(1)}',
          Rect.fromLTRB(-r * 1.2, -r * 1.8, r * 1.2, r * 1.3),
          (c) => outfit.paint(c, r),
          sharpness: 1.4,
        ),
        Offset.zero,
      );
    }
    canvas.restore();
  }

  void _face(Canvas canvas, double r, Mood mood, double phase, double look) {
    const ink = Color(0xE61B1B2F);
    final eyeY = -r * 0.08;
    final eyeDx = r * 0.3;
    final lx = look * r * 0.07;
    final blinking = (time + phase) % 4.3 < 0.13;

    // Blush.
    final blush = Paint()..color = const Color(0x40FF5A7A);
    canvas.drawCircle(Offset(-r * 0.52, r * 0.2), r * 0.13, blush);
    canvas.drawCircle(Offset(r * 0.52, r * 0.2), r * 0.13, blush);

    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.09;

    // Eyes.
    if (mood == Mood.cheer) {
      for (final sx in [-1.0, 1.0]) {
        final e = Offset(sx * eyeDx, eyeY);
        canvas.drawArc(
          Rect.fromCenter(center: e, width: r * 0.32, height: r * 0.3),
          math.pi * 1.1,
          math.pi * 0.8,
          false,
          stroke,
        );
      }
    } else {
      final big = mood == Mood.surprised || mood == Mood.excited;
      final h = blinking ? r * 0.04 : r * (big ? 0.3 : 0.24);
      final w = r * (big ? 0.22 : 0.19);
      for (final sx in [-1.0, 1.0]) {
        final e = Offset(sx * eyeDx + lx, eyeY);
        canvas.drawOval(Rect.fromCenter(center: e, width: w, height: h), Paint()..color = ink);
        if (!blinking) {
          canvas.drawCircle(e.translate(w * 0.18, -h * 0.22), w * 0.2, Paint()..color = Colors.white);
        }
      }
      if (mood == Mood.worried) {
        // Slanted brows.
        for (final sx in [-1.0, 1.0]) {
          canvas.drawLine(
            Offset(sx * (eyeDx + r * 0.1), eyeY - r * 0.2),
            Offset(sx * (eyeDx - r * 0.08), eyeY - r * 0.27),
            stroke..strokeWidth = r * 0.06,
          );
        }
        stroke.strokeWidth = r * 0.09;
      }
    }

    // Mouth.
    final m = Offset(lx * 0.5, r * 0.3);
    switch (mood) {
      case Mood.cheer:
        final path = Path()
          ..moveTo(m.dx - r * 0.2, m.dy - r * 0.05)
          ..quadraticBezierTo(m.dx, m.dy + r * 0.38, m.dx + r * 0.2, m.dy - r * 0.05)
          ..close();
        canvas.drawPath(path, Paint()..color = ink);
        canvas.drawCircle(Offset(m.dx, m.dy + r * 0.1), r * 0.07, Paint()..color = const Color(0xFFFF7A90));
      case Mood.happy:
        canvas.drawArc(
          Rect.fromCenter(center: m.translate(0, -r * 0.06), width: r * 0.4, height: r * 0.28),
          0.15 * math.pi,
          0.7 * math.pi,
          false,
          stroke,
        );
      case Mood.worried:
        canvas.drawArc(
          Rect.fromCenter(center: m.translate(0, r * 0.06), width: r * 0.32, height: r * 0.2),
          1.15 * math.pi,
          0.7 * math.pi,
          false,
          stroke,
        );
      case Mood.surprised:
      case Mood.excited:
        canvas.drawOval(Rect.fromCenter(center: m, width: r * 0.17, height: r * 0.21), Paint()..color = ink);
    }
  }

  /// A glossy candy ball: soft contact shadow, deep body shading, bounced
  /// light from below, a crisp specular highlight and a fine outline.
  void _ball(Canvas canvas, Offset c, Color color, double r) {
    if (Palette.dark) {
      // At night the balls glow softly in their own color.
      final halo = Rect.fromCircle(center: c, radius: r * 1.4);
      canvas.drawCircle(
        c,
        r * 1.4,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.45), color.withValues(alpha: 0)],
            stops: const [0.55, 1],
          ).createShader(halo),
      );
    }
    // Contact shadow on whatever is underneath.
    final sh = Rect.fromCenter(center: c.translate(0, r * 0.88), width: r * 1.7, height: r * 0.55);
    canvas.drawOval(
      sh,
      Paint()..shader = const RadialGradient(colors: [Color(0x40301A08), Color(0x00301A08)]).createShader(sh),
    );
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.38),
          radius: 1.05,
          colors: [
            Color.lerp(color, Colors.white, 0.6)!,
            Color.lerp(color, Colors.white, 0.08)!,
            color,
            Color.lerp(color, Colors.black, 0.28)!,
          ],
          stops: const [0.0, 0.3, 0.62, 1.0],
        ).createShader(rect),
    );
    // Bounced light along the bottom edge.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.15, 1.05),
          radius: 0.62,
          colors: [Color.lerp(color, Colors.white, 0.45)!.withValues(alpha: 0.75), color.withValues(alpha: 0)],
        ).createShader(rect),
    );
    // Soft broad shine, then the sharp highlight.
    canvas.drawCircle(
      c.translate(-r * 0.3, -r * 0.35),
      r * 0.55,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.38), Colors.white.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c.translate(-r * 0.3, -r * 0.35), radius: r * 0.55)),
    );
    canvas.save();
    canvas.translate(c.dx - r * 0.42, c.dy - r * 0.5);
    canvas.rotate(-0.6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 0.42, height: r * 0.22),
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
    canvas.restore();
    canvas.drawCircle(c.translate(r * 0.45, r * 0.42), r * 0.06, Paint()..color = Colors.white.withValues(alpha: 0.5));
    canvas.drawCircle(
      c,
      r - r * 0.02,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04
        ..color = Color.lerp(color, Colors.black, 0.35)!.withValues(alpha: 0.35),
    );
  }
}
