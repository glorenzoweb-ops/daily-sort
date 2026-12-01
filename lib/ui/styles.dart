import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// The app's named text styles, so the same kind of text looks the same on
/// every screen. They follow dark mode, so they're getters. Titles and big
/// numbers use `Palette.display`.
abstract final class Styles {
  /// The title of a row or card ("Unlimited hints", "Candy").
  static TextStyle get title => TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Palette.ink);

  /// A sheet's opening line, under its title.
  static TextStyle get body => TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.inkSoft);

  /// Explanations and secondary lines.
  static TextStyle get note => TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft);

  /// A secondary line that needs a little more weight ("Best: 12 days").
  static TextStyle get noteStrong => TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.inkSoft);

  /// The small print under a row or button.
  static TextStyle get small => TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.inkSoft);

  /// The smallest print: captions, terms, dates.
  static TextStyle get tiny => TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.inkSoft);

  /// Labels on chips and small buttons.
  static TextStyle get label => TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.ink);
  static TextStyle get labelSmall => TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Palette.ink);
}

/// Corner roundness, from chips to cards. Pills use half their height.
abstract final class Radii {
  static const double small = 10;
  static const double medium = 16;
  static const double card = 20;
}

/// The hues an [IconBadge] can take. Each has a strong icon color and a
/// soft background, for light and for dark mode.
enum Hue {
  green(Color(0xFF2E9E78), Color(0xFFDDF2E8), Color(0xFF1C3A31)),
  coral(Color(0xFFC8553D), Color(0xFFFBE3DC), Color(0xFF3A2320)),
  gold(Color(0xFFC98A12), Color(0xFFFCEFCF), Color(0xFF3A3018)),
  blue(Color(0xFF3B7DD8), Color(0xFFDFEBFB), Color(0xFF1C2A40)),
  purple(Color(0xFF8A5CD0), Color(0xFFEDE4FA), Color(0xFF2C2240)),
  pink(Color(0xFFD0508A), Color(0xFFFBE2EE), Color(0xFF3C1F2E)),
  slate(Color(0xFF6B7287), Color(0xFFE9EAF0), Color(0xFF2A2C38));

  final Color strong;
  final Color soft;
  final Color softDark;
  const Hue(this.strong, this.soft, this.softDark);

  // By day a touch deeper, so every hue clears 3:1 on its soft disc.
  Color get icon => Color.lerp(strong, Palette.dark ? Colors.white : Colors.black, Palette.dark ? 0.25 : 0.12)!;
  Color get background => Palette.dark ? softDark : soft;
}

/// A rounded icon on a soft tinted disc: the app's one way of putting a
/// picture beside a row, in place of emoji (which look different on every
/// phone).
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Hue tint;
  final double size;
  const IconBadge(this.icon, this.tint, {super.key, this.size = 36});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: tint.background, shape: BoxShape.circle),
    child: Icon(icon, color: tint.icon, size: size * 0.55),
  );
}
