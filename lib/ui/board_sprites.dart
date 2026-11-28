part of 'board_view.dart';

/// How a ball buddy feels.
enum Mood { worried, happy, cheer, surprised, excited }

class _Spark {
  final Offset origin;
  final Offset v;
  final double born;
  final Color color;
  final double size;
  final bool round;
  final double spin;
  const _Spark(this.origin, this.v, this.born, this.color, this.size, this.round, this.spin);
}

/// A pre-rendered piece of the board, and where it goes (logical pixels).
class _Sprite {
  final ui.Image image;
  final Rect bounds;
  _Sprite(this.image, this.bounds);
}

/// Everything on the board that looks the same frame after frame (glass,
/// shelf, corks, balls, soft glows) is drawn once into an image and then just
/// stamped. Gradients and blurs are the expensive part on phones.
class _Sprites {
  Size? _size;
  double _dpr = 1;
  final Map<String, _Sprite> _cache = {};

  /// Throws everything away when the board size or screen density changes.
  void prepare(Size size, double dpr) {
    if (size == _size && dpr == _dpr) return;
    dispose();
    _size = size;
    _dpr = dpr;
  }

  bool has(String key) => _cache.containsKey(key);

  _Sprite get(String key, Rect bounds, void Function(Canvas) draw, {double sharpness = 1}) {
    final hit = _cache[key];
    if (hit != null) return hit;
    final scale = _dpr * sharpness;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(scale);
    c.translate(-bounds.left, -bounds.top);
    draw(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync(
      math.max(1, (bounds.width * scale).ceil()),
      math.max(1, (bounds.height * scale).ceil()),
    );
    pic.dispose();
    return _cache[key] = _Sprite(img, bounds);
  }

  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  void draw(Canvas canvas, _Sprite s, Offset at, {double opacity = 1}) {
    final src = Rect.fromLTWH(0, 0, s.image.width.toDouble(), s.image.height.toDouble());
    if (opacity >= 1) {
      canvas.drawImageRect(s.image, src, s.bounds.shift(at), _paint);
    } else {
      canvas.drawImageRect(
        s.image,
        src,
        s.bounds.shift(at),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: opacity.clamp(0.0, 1.0)),
      );
    }
  }

  void dispose() {
    for (final s in _cache.values) {
      s.image.dispose();
    }
    _cache.clear();
  }
}
