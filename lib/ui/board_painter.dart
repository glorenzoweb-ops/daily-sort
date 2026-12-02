part of 'board_view.dart';

class _BoardPainter extends CustomPainter {
  final BoardLayout layout;
  final BoardState board;
  final Poured? pending;
  final double pourT;
  final int? liftTube;
  final double liftT;
  final int? shakeTube;
  final double shakeT;
  final int? glowTube;
  final double glowT;
  final double winT;
  final bool won;
  final double time;

  /// Where Unwind's breathing glow is in its breath, in seconds: the
  /// music's own clock while music plays, so the glow and the music swell
  /// and settle together.
  final double breathTime;
  final Map<int, double> landAt;
  final List<_Spark> sparks;
  final double shakeAt;

  /// When a wrong color was offered to the picky tube (its note shows).
  final double pickyNoteAt;
  final int? lookTube;
  final bool breathe;
  final _Sprites sprites;
  final double dpr;

  /// Nothing is moving: a good moment to prepare one sprite we'll need later.
  final bool idle;

  /// A hint to show (the tube to pick, then the tube to pour into).
  final Move? hint;
  final int? selected;

  _BoardPainter({
    this.idle = false,
    this.hint,
    this.selected,
    required this.sprites,
    required this.dpr,
    this.breathe = false,
    required this.time,
    required this.breathTime,
    required this.landAt,
    required this.sparks,
    required this.shakeAt,
    this.pickyNoteAt = -10,
    required this.lookTube,
    required this.layout,
    required this.board,
    required this.pending,
    required this.pourT,
    required this.liftTube,
    required this.liftT,
    required this.shakeTube,
    required this.shakeT,
    required this.glowTube,
    required this.glowT,
    required this.winT,
    required this.won,
  });

  static double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final t = PerfLog.start();
    _paint(canvas, size);
    PerfLog.stop('board: draw', t);
  }

  void _paint(Canvas canvas, Size size) {
    final L = layout;
    final p = pending;
    sprites.prepare(L.size, dpr);
    // Tiny screen shake right after a tube completes.
    final sd = time - shakeAt;
    final still = Motion.reduced;
    canvas.save();
    if (!still && sd >= 0 && sd < 0.3) {
      final k = (1 - sd / 0.3) * L.ball * 0.06;
      canvas.translate(math.sin(sd * 70) * k, math.cos(sd * 53) * k);
    }
    final lookX = lookTube == null ? null : L.cx(lookTube!);
    if (breathe) _breathing(canvas, size);
    sprites.draw(canvas, sprites.get('shelf', (Offset.zero & L.size).inflate(L.ball * 1.5), _shelf), Offset.zero);
    _reflections(canvas);
    final r0 = L.tubeRect(0);
    for (var i = 0; i < board.tubeCount; i++) {
      var dx = 0.0, dy = 0.0;
      if (!still && i == shakeTube && shakeT > 0 && shakeT < 1) {
        dx = math.sin(shakeT * math.pi * 6) * 7 * (1 - shakeT);
      }
      if (!still && won && winT > 0) {
        final t = _seg(winT, i * 0.065, i * 0.065 + 0.32);
        dy = -math.sin(t * math.pi) * L.ball * 0.55;
      }
      canvas.save();
      canvas.translate(dx, dy);

      // Jelly: the tube and its balls wobble for a moment after a landing.
      final wob = still ? 0.0 : _wobble(i);
      final ri = L.tubeRect(i);
      final shift = Offset(ri.left - r0.left, 0);
      canvas.translate(ri.center.dx, ri.bottom);
      canvas.scale(1 + 0.03 * wob, 1 - 0.015 * wob);
      canvas.translate(-ri.center.dx, -ri.bottom);

      final complete = board.isTubeComplete(i) && p == null;
      var glow = 0.0;
      if (i == glowTube && glowT > 0 && glowT < 1) glow = math.sin(glowT * math.pi);
      if (won && complete) glow = math.max(glow, still ? 0.6 : 0.55 + 0.25 * math.sin(winT * math.pi * 4 + i));
      final doneColor = complete ? Palette.balls[board.tubes[i].first] : null;
      final pickyColor = board.isPicky(i) ? Palette.balls[board.rules.pickyColor] : null;
      if (glow > 0) _glowAround(canvas, ri, doneColor ?? Palette.gold, glow);
      // A ball is up: the tubes it can go into glow softly, the rest dim.
      final choosing = selected != null && p == null && !won && i != selected;
      final canGo = choosing && board.canPour(selected!, i);
      final pick = liftT.clamp(0.0, 1.0);
      if (canGo && pick > 0) _glowAround(canvas, ri, Palette.gold, 0.5 * pick);
      sprites.draw(
        canvas,
        sprites.get(
          'back:${doneColor?.toARGB32()}:${pickyColor?.toARGB32()}',
          r0.inflate(2),
          (c) => _tubeBack(c, r0, doneColor, pickyColor),
        ),
        shift,
      );
      if (doneColor != null && glow > 0) {
        canvas.drawRRect(_tubeShape(ri), Paint()..color = doneColor.withValues(alpha: 0.22 * glow));
      }

      // Balls resting in the tube.
      final t = board.tubes[i];
      var n = t.length;
      if (p != null && p.move.from == i) n -= p.count;
      for (var k = 0; k < n; k++) {
        var y = L.slotY(k);
        final lifted = p == null && i == liftTube && k == n - 1 && liftT > 0;
        if (lifted) {
          y = y + (L.liftY - y) * liftT;
        }
        final Mood mood;
        if (won || complete) {
          mood = Mood.cheer;
        } else if (lifted && liftT > 0.5) {
          mood = Mood.surprised;
        } else if ((k > 0 && t[k - 1] == t[k]) || (k + 1 < n && t[k + 1] == t[k])) {
          mood = Mood.happy;
        } else {
          mood = Mood.worried;
        }
        // Balls nearer the top wobble more.
        final jelly = wob * (0.4 + 0.6 * (k + 1) / math.max(1, n));
        _buddy(canvas, Offset(L.cx(i), y), t[k], L.ball / 2, mood, i * 7 + k * 13, lookX, jelly);
      }
      final w = r0.width;
      sprites.draw(
        canvas,
        sprites.get(
          'front:${pickyColor?.toARGB32()}',
          Rect.fromLTRB(r0.left - w * 0.15, r0.top - w * 0.7, r0.right + w * 0.15, r0.bottom + 2),
          (c) => _tubeFront(c, r0, pickyColor),
        ),
        shift,
      );
      if (board.isLocked(i)) _lockMark(canvas, L.tubeRect(i), board.lockRemaining);
      if (doneColor != null) {
        // The cork drops in (with a bounce) right after the tube completes.
        var drop = 1.0;
        if (i == glowTube && glowT > 0 && glowT < 1) drop = _seg(glowT, 0.0, 0.42);
        if (drop > 0) {
          final fall = (1 - (still ? Curves.easeOut : Curves.bounceOut).transform(drop)) * w * 1.8;
          final h = w * 0.46;
          sprites.draw(
            canvas,
            sprites.get(
              'cork:${doneColor.toARGB32()}',
              Rect.fromLTRB(r0.left - w * 0.1, r0.top - h * 0.95 - 3, r0.right + w * 0.1, r0.top + h * 0.3),
              (c) => _cork(c, r0, doneColor, board.tubes[i].first),
            ),
            shift.translate(0, -fall),
            opacity: _seg(drop, 0, 0.15),
          );
        }
      }

      // Dim the tubes it can't go into (cork included).
      if (choosing && !canGo && pick > 0) {
        canvas.drawRRect(
          _tubeShape(ri).inflate(3),
          Paint()..color = Palette.background.withValues(alpha: (Palette.dark ? 0.5 : 0.42) * pick),
        );
      }
      canvas.restore();
    }
    for (var i = 0; i < board.tubeCount; i++) {
      if (board.isPicky(i)) _pickyBadge(canvas, i);
    }
    if (!still && glowTube != null && glowT > 0.36 && glowT < 1 && board.isTubeComplete(glowTube!)) {
      _sparkleRing(canvas, glowTube!, _seg(glowT, 0.36, 1));
    }
    if (p != null) _flying(canvas, p);
    if (hint != null && !won) _hint(canvas, hint!);
    _pickyNote(canvas);
    canvas.restore();
    _drawSparks(canvas);
    if (idle) _prepareNext();
  }

  /// Builds, one per idle frame, the images a completed tube and the win will
  /// need (colored tube glass, corks, glows). Making them on the spot means a
  /// round trip to the graphics card right at the big moment, which shows up
  /// as a hitch on phones.
  void _prepareNext() {
    final L = layout;
    final r0 = L.tubeRect(0);
    final w = r0.width;
    final colors = <int>{for (final t in board.tubes) ...t};
    final picky = board.rules.pickyTube == null ? null : Palette.balls[board.rules.pickyColor];
    final jobs = <(String, Rect, void Function(Canvas))>[
      for (final c in colors) ...[
        ('back:${Palette.balls[c].toARGB32()}:null', r0.inflate(2), (cv) => _tubeBack(cv, r0, Palette.balls[c], null)),
        (
          'cork:${Palette.balls[c].toARGB32()}',
          Rect.fromLTRB(r0.left - w * 0.1, r0.top - w * 0.46 * 0.95 - 3, r0.right + w * 0.1, r0.top + w * 0.46 * 0.3),
          (cv) => _cork(cv, r0, Palette.balls[c], c),
        ),
      ],
      if (picky != null)
        ('back:${picky.toARGB32()}:${picky.toARGB32()}', r0.inflate(2), (cv) => _tubeBack(cv, r0, picky, picky)),
      ('glow', r0.inflate(40), _glowSprite),
    ];
    // Reflections of every color, ready before a ball lands at the bottom.
    final y = L.tubeTop + L.tubeH, h = L.ball * 0.34;
    final rr = Rect.fromCenter(center: Offset(L.cx(0), y + h * 0.15), width: L.ball * 0.8, height: h * 0.55);
    for (final c in colors) {
      final color = Palette.balls[c];
      jobs.add((
        'refl:${color.toARGB32()}:${Palette.dark}',
        rr.inflate(h),
        (cv) => cv.drawOval(
          rr,
          Paint()
            ..color = color.withValues(alpha: Palette.dark ? 0.35 : 0.22)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.3),
        ),
      ));
    }
    for (final (key, bounds, draw) in jobs) {
      if (sprites.has(key)) continue;
      sprites.get(key, bounds, draw);
      return; // one per frame
    }
  }

  void _glowSprite(Canvas c) => c.drawRRect(
    _tubeShape(layout.tubeRect(0)).inflate(2),
    Paint()
      ..color = Colors.white
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
  );

  /// A wooden shelf the tubes stand on, with a soft shadow under each tube.
  void _shelf(Canvas canvas) {
    final L = layout;
    // The marble theme can paint the wood (cream, mahogany, black lacquer),
    // more gently at night so the shelf doesn't outshine the marbles.
    final tint = Palette.shelfTint;
    final paint = tint == null || !Palette.dark ? tint : (tint.$1, tint.$2 * 0.5);
    Color wood(Color c) => Palette.tinted(c, paint);
    final y = L.tubeTop + L.tubeH;
    // The shelf overhangs the tubes a little, but stays clear of the edges.
    final overhang = math.max(2.0, math.min(L.gap * 1.2, L.x0 - 6));
    final left = L.x0 - overhang, right = L.x0 + L.tubes * L.tubeW + (L.tubes - 1) * L.gap + overhang;
    final h = L.ball * 0.34;
    final top = Rect.fromLTRB(left, y - h * 0.25, right, y + h * 0.55);
    final front = Rect.fromLTRB(left, top.bottom - 1, right, top.bottom + h * 0.6);
    // Shadow the shelf casts.
    canvas.drawRRect(
      RRect.fromRectAndRadius(front.shift(Offset(0, h * 0.5)).inflate(h * 0.2), Radius.circular(h)),
      Paint()
        ..color = const Color(0x22301E0A)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.9),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(front, bottomLeft: Radius.circular(h * 0.5), bottomRight: Radius.circular(h * 0.5)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Palette.dark
              ? [wood(const Color(0xFF5A3E2A)), wood(const Color(0xFF412C1E))]
              : [wood(const Color(0xFFD9A877)), wood(const Color(0xFFC18E5E))],
        ).createShader(front),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(top, Radius.circular(h * 0.4)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Palette.dark
              ? [wood(const Color(0xFF7C5A3E)), wood(const Color(0xFF684A32))]
              : [wood(const Color(0xFFF6D9B4)), wood(const Color(0xFFE9C392))],
        ).createShader(top),
    );
    // Wood grain.
    final grain = Paint()
      ..color = const Color(0x1A7A4A1E)
      ..strokeWidth = 1;
    for (var k = 0; k < 3; k++) {
      final gy = top.top + top.height * (0.3 + k * 0.22);
      canvas.drawLine(Offset(left + 10 + k * 23, gy), Offset(right - 14 - k * 31, gy), grain);
    }
    // A bevel: light catches the front edge of the top board.
    canvas.drawLine(
      Offset(left + h * 0.4, top.bottom - 1.2),
      Offset(right - h * 0.4, top.bottom - 1.2),
      Paint()
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: Palette.dark ? 0.16 : 0.45),
    );
    // Contact shadows.
    for (var i = 0; i < L.tubes; i++) {
      final c = Offset(L.cx(i), y + h * 0.05);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: L.tubeW * 1.15, height: h * 0.7),
        Paint()
          ..color = const Color(0x33402810)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.25),
      );
    }
  }

  /// A gold ring on the tube to pour into, and a bouncing arrow over the
  /// tube to tap next.
  void _hint(Canvas canvas, Move m) {
    final L = layout;
    final pulse = 0.5 + 0.5 * math.sin(time * 5);
    // The ring and the arrow point at the same tube: the one to tap next.
    final next = selected == m.from ? m.to : m.from;
    final ring = L.tubeRect(next).inflate(L.ball * 0.12 + pulse * 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(ring, Radius.circular(ring.width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Palette.gold.withValues(alpha: 0.55 + 0.45 * pulse),
    );
    final x = L.cx(next);
    final tip = (selected == m.from ? L.tubeTop - L.ball * 0.25 : L.liftY - L.ball * 0.2) - pulse * L.ball * 0.3;
    final s = L.ball * 0.42;
    final arrow = Path()
      ..moveTo(x, tip)
      ..lineTo(x + s, tip - s)
      ..lineTo(x + s * 0.38, tip - s)
      ..lineTo(x + s * 0.38, tip - s * 1.9)
      ..lineTo(x - s * 0.38, tip - s * 1.9)
      ..lineTo(x - s * 0.38, tip - s)
      ..lineTo(x - s, tip - s)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()
        ..color = Palette.navy.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(arrow, Paint()..color = Palette.gold);
  }

  void _breathing(Canvas canvas, Size size) {
    final L = layout;
    // 10-second breath: 4 s in, 6 s out (about 6 breaths a minute, the
    // pace used in slow-breathing relaxation exercises), the music's curve.
    final b = breathAt(breathTime);
    final row = Rect.fromLTRB(L.x0, L.tubeTop, L.x0 + L.tubes * L.tubeW + (L.tubes - 1) * L.gap, L.tubeTop + L.tubeH);
    // Pre-blurred once; each frame just scales and fades it.
    final base = row.inflate(L.ball * 0.6);
    final pad = L.ball * 4;
    final sprite = sprites.get(
      'breath',
      base.inflate(pad),
      (c) => c.drawRRect(
        RRect.fromRectAndRadius(base, Radius.circular(L.ball * 1.5)),
        Paint()
          ..color = const Color(0xFFFFD27A)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, L.ball * 1.2),
      ),
    );
    final grow = L.ball * 0.9 * b;
    canvas.drawImageRect(
      sprite.image,
      Rect.fromLTWH(0, 0, sprite.image.width.toDouble(), sprite.image.height.toDouble()),
      sprite.bounds.inflate(grow),
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Colors.white.withValues(alpha: 0.10 + 0.22 * b),
    );
    // A quiet cue under the tubes.
    final inhaling = time % 10 < 4;
    final label = inhaling ? 'breathe in' : 'breathe out';
    final edge = inhaling ? (time % 10) / 4 : ((time % 10) - 4) / 6;
    final alpha = (Palette.dark ? 0.9 : 0.65) + math.sin(edge * math.pi).clamp(0.0, 1.0) * (Palette.dark ? 0.1 : 0.35);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Palette.inkSoft.withValues(alpha: alpha),
          fontSize: math.max(13, L.ball * 0.32),
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final y = math.min(size.height - tp.height - 2, row.bottom + L.ball * 0.55);
    tp.paint(canvas, Offset((size.width - tp.width) / 2, y));
  }

  double _wobble(int tube) {
    final t0 = landAt[tube];
    if (t0 == null) return 0;
    final d = time - t0;
    if (d < 0 || d > 0.8) return 0;
    return math.exp(-d * 6) * math.cos(d * 30);
  }

  void _drawSparks(Canvas canvas) {
    final g = layout.ball * 14;
    for (final s in sparks) {
      final d = time - s.born;
      if (d < 0 || d > 1.3) continue;
      final pos = s.origin + s.v * d + Offset(0, 0.5 * g * d * d);
      final paint = Paint()..color = s.color.withValues(alpha: (1 - d / 1.3).clamp(0.0, 1.0));
      if (s.round) {
        canvas.drawCircle(pos, s.size, paint);
      } else {
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(s.spin * d * 3);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: s.size * 2.2, height: s.size * 1.1), paint);
        canvas.restore();
      }
    }
  }

  /// Each tube's bottom ball glows faintly in the shelf's polish.
  void _reflections(Canvas canvas) {
    final L = layout;
    final y = L.tubeTop + L.tubeH;
    final h = L.ball * 0.34;
    for (var i = 0; i < board.tubeCount; i++) {
      final t = board.tubes[i];
      if (t.isEmpty) continue;
      final c = Palette.balls[t.first];
      // Blurred once per color, then stamped: a blur every frame is costly.
      final r0 = Rect.fromCenter(center: Offset(L.cx(0), y + h * 0.15), width: L.ball * 0.8, height: h * 0.55);
      final sprite = sprites.get(
        'refl:${c.toARGB32()}:${Palette.dark}',
        r0.inflate(h),
        (cv) => cv.drawOval(
          r0,
          Paint()
            ..color = c.withValues(alpha: Palette.dark ? 0.35 : 0.22)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.3),
        ),
      );
      sprites.draw(canvas, sprite, Offset(L.cx(i) - L.cx(0), 0));
    }
  }

  /// "Only takes red" over the picky tube, for a moment after a wrong try.
  void _pickyNote(Canvas canvas) {
    final i = board.rules.pickyTube;
    final d = time - pickyNoteAt;
    if (i == null || d < 0 || d > 1.6) return;
    final alpha = (d < 0.15 ? d / 0.15 : (d > 1.3 ? (1.6 - d) / 0.3 : 1.0)).clamp(0.0, 1.0);
    final L = layout;
    final color = Palette.balls[board.rules.pickyColor];
    final tp = TextPainter(
      text: TextSpan(
        text: 'only takes ${ballName(board.rules.pickyColor)}',
        style: TextStyle(
          fontSize: math.max(12, L.ball * 0.3),
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rise = (1 - Curves.easeOut.transform((d / 0.3).clamp(0.0, 1.0))) * L.ball * 0.2;
    final box = Rect.fromCenter(
      center: Offset(L.cx(i), L.tubeRect(i).top - L.ball * 0.75 + rise),
      width: tp.width + 18,
      height: tp.height + 8,
    );
    // Keep the label on screen at the edges.
    final dx = box.left < 4 ? 4 - box.left : (box.right > L.size.width - 4 ? L.size.width - 4 - box.right : 0.0);
    final r = box.shift(Offset(dx, 0));
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
      Paint()..color = Color.lerp(color, Colors.black, 0.2)!.withValues(alpha: 0.95 * alpha),
    );
    tp.paint(canvas, Offset(r.left + 9, r.top + 4));
    tp.dispose();
  }

  /// A tag on the shelf under the picky tube: the only color it takes.
  void _pickyBadge(Canvas canvas, int i) {
    final L = layout;
    final c = Offset(L.cx(i), L.tubeTop + L.tubeH + L.ball * 0.36);
    final r = L.ball * 0.24;
    canvas.drawCircle(c.translate(0, r * 0.15), r * 1.05, Paint()..color = const Color(0x33301E0A));
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    final color = Palette.balls[board.rules.pickyColor];
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.2
        ..color = color,
    );
    canvas.drawCircle(c, r * 0.32, Paint()..color = color);
  }

  /// Sparkles burst out around a cork as it lands.
  void _sparkleRing(Canvas canvas, int tube, double t) {
    final L = layout;
    final center = Offset(L.cx(tube), L.tubeTop - L.ball * 0.15);
    final color = board.tubes[tube].isEmpty ? Palette.gold : Palette.balls[board.tubes[tube].first];
    final e = Curves.easeOutCubic.transform(t);
    final radius = L.ball * (0.45 + 1.1 * e);
    final alpha = (1 - t).clamp(0.0, 1.0);
    for (var k = 0; k < 10; k++) {
      final a = k / 10 * math.pi * 2 + 0.3;
      final pos = center + Offset(math.cos(a), math.sin(a) * 0.75) * radius;
      final s = L.ball * (k.isEven ? 0.13 : 0.09) * (1 - 0.4 * t);
      final star = Path()
        ..moveTo(pos.dx, pos.dy - s)
        ..quadraticBezierTo(pos.dx, pos.dy, pos.dx + s, pos.dy)
        ..quadraticBezierTo(pos.dx, pos.dy, pos.dx, pos.dy + s)
        ..quadraticBezierTo(pos.dx, pos.dy, pos.dx - s, pos.dy)
        ..quadraticBezierTo(pos.dx, pos.dy, pos.dx, pos.dy - s)
        ..close();
      canvas.drawPath(star, Paint()..color = (k % 3 == 0 ? Palette.gold : color).withValues(alpha: alpha));
    }
  }

  void _flying(Canvas canvas, Poured p) {
    final L = layout;
    final src = p.before.tubes[p.move.from];
    final dstLen = p.before.tubes[p.move.to].length;
    const stagger = 0.13;
    final span = 1 - stagger * (p.count - 1);
    final color = Palette.balls[p.color];
    for (var q = 0; q < p.count; q++) {
      // q = 0 is the top ball; it was already lifted when selected.
      final startY = q == 0 ? L.liftY : L.slotY(src.length - 1 - q);
      final endY = L.slotY(dstLen + q);
      double tq(double t) => _seg(t, q * stagger, q * stagger + span);
      final t = tq(pourT);
      // A liquid ribbon of color trails the ball while it's in the air,
      // tapering to a point behind it.
      if (t > 0.04 && t < 0.88) {
        const steps = 9;
        final pts = <Offset>[];
        for (var g = 0; g <= steps; g++) {
          final (gx, gy, _, _) = _flight(tq(pourT - g * 0.022 * span), startY, endY, p);
          pts.add(Offset(gx, gy));
        }
        final left = <Offset>[], right = <Offset>[];
        for (var g = 0; g <= steps; g++) {
          final a = pts[math.max(0, g - 1)], b = pts[math.min(steps, g + 1)];
          var d = b - a;
          if (d.distance < 0.01) d = const Offset(0, 1);
          final n = Offset(-d.dy, d.dx) / d.distance;
          final w = L.ball * 0.36 * (1 - g / steps);
          left.add(pts[g] + n * w);
          right.add(pts[g] - n * w);
        }
        final ribbon = Path()..addPolygon([...left, ...right.reversed], true);
        final fade = t < 0.12 ? _seg(t, 0.04, 0.12) : 1 - _seg(t, 0.8, 0.88);
        canvas.drawPath(
          ribbon,
          Paint()
            ..shader = ui.Gradient.linear(pts.first, pts.last, [
              color.withValues(alpha: 0.42 * fade),
              color.withValues(alpha: 0),
            ]),
        );
      }
      final (x, y, scaleX, scaleY) = _flight(t, startY, endY, p);
      canvas.save();
      canvas.translate(x, y + (1 - scaleY) * L.ball / 2);
      canvas.scale(scaleX, scaleY);
      _buddy(canvas, Offset.zero, p.color, L.ball / 2, Mood.excited, 99 + q, L.cx(p.move.to), 0);
      canvas.restore();
    }
  }

  /// Where a pouring ball is at time [t] (0..1): position and squash/stretch.
  (double, double, double, double) _flight(double t, double startY, double endY, Poured p) {
    final L = layout;
    final x0 = L.cx(p.move.from), x1 = L.cx(p.move.to);
    if (t < 0.22) {
      final u = Curves.easeOut.transform(_seg(t, 0, 0.22));
      return (x0, startY + (L.liftY - startY) * u, 1 - 0.06 * u, 1 + 0.08 * u);
    } else if (t < 0.62) {
      final u = Curves.easeInOut.transform(_seg(t, 0.22, 0.62));
      // Stretch along the motion while it travels sideways.
      final speed = math.sin(u * math.pi);
      return (x0 + (x1 - x0) * u, L.liftY - speed * L.ball * 0.55, 1 + 0.14 * speed, 1 - 0.1 * speed);
    } else if (t < 0.86) {
      final u = Curves.easeIn.transform(_seg(t, 0.62, 0.86));
      return (x1, L.liftY + (endY - L.liftY) * u, 1 - 0.07 * u, 1 + 0.12 * u);
    } else if (t < 0.93) {
      // Squash on landing...
      final u = math.sin(_seg(t, 0.86, 0.93) * math.pi);
      return (x1, endY, 1 + 0.16 * u, 1 - 0.16 * u);
    }
    // ...then a tiny hop as it settles.
    final u = math.sin(_seg(t, 0.93, 1) * math.pi);
    return (x1, endY - u * L.ball * 0.1, 1, 1);
  }

  /// Soft colored glow behind a tube, from one pre-blurred image.
  void _glowAround(Canvas canvas, Rect r, Color color, double glow) {
    final r0 = layout.tubeRect(0);
    final sprite = sprites.get('glow', r0.inflate(40), _glowSprite);
    canvas.drawImageRect(
      sprite.image,
      Rect.fromLTWH(0, 0, sprite.image.width.toDouble(), sprite.image.height.toDouble()),
      sprite.bounds.shift(Offset(r.left - r0.left, r.top - r0.top)),
      Paint()
        ..filterQuality = FilterQuality.low
        ..colorFilter = ColorFilter.mode(color.withValues(alpha: 0.6 * glow), BlendMode.srcIn),
    );
  }

  static RRect _tubeShape(Rect r) => RRect.fromRectAndCorners(
    r,
    topLeft: Radius.circular(r.width * 0.12),
    topRight: Radius.circular(r.width * 0.12),
    bottomLeft: Radius.circular(r.width / 2),
    bottomRight: Radius.circular(r.width / 2),
  );

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
