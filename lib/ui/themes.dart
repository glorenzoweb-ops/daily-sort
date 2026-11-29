import 'package:material_ui/material_ui.dart';

import '../services/premium.dart';
import 'palette.dart';

/// A set of marble colors, with a matching room. Same roles as
/// [Palette.candyBalls] (red, yellow, green, blue, purple, orange), so the
/// share emoji still match. Colorblind mode always uses its own safe set.
class BallTheme {
  final String id;
  final String name;
  final String blurb;

  /// The marbles in light mode.
  final List<Color> colors;

  /// The marbles in dark mode, tuned to glow on the night background.
  final List<Color> night;

  /// How the sky and shelf change with this theme (none for Candy).
  final ThemeScene scene;

  /// The pack that unlocks it, or null for the free default.
  final Product? product;
  const BallTheme(
    this.id,
    this.name,
    this.blurb,
    this.colors,
    this.night, {
    this.scene = const ThemeScene(),
    this.product,
  });

  List<Color> colorsFor({required bool dark}) => dark ? night : colors;
}

/// The room around the board: a tint over the sky by day and by night, and
/// a tint over the wooden shelf. Each is a color and how much of it to mix
/// in (0 to 1).
class ThemeScene {
  final Tint? sky, nightSky, shelf;
  const ThemeScene({this.sky, this.nightSky, this.shelf});
}

const candyTheme = BallTheme('candy', 'Candy', 'The classic', Palette.candyBalls, Palette.candyBallsNight);

/// Macaron colors on a blush sky and a painted cream shelf.
const pastelTheme = BallTheme(
  'pastel',
  'Pastel',
  'Soft macaron colors',
  [Color(0xFFE7809E), Color(0xFFFEDF80), Color(0xFF8FDFB4), Color(0xFF79B6F4), Color(0xFFA57CD2), Color(0xFFFEA06E)],
  [Color(0xFFF090AB), Color(0xFFFFE38D), Color(0xFF9CE4BD), Color(0xFF8CC3FC), Color(0xFFB38EDE), Color(0xFFFFAE85)],
  scene: ThemeScene(
    sky: (Color(0xFFFFC9DC), 0.28),
    nightSky: (Color(0xFF6B4E8A), 0.22),
    shelf: (Color(0xFFFFEDEF), 0.6),
  ),
  product: themePastel,
);

/// Gemstones on a velvet dusk and a dark mahogany shelf.
const jewelTheme = BallTheme(
  'jewel',
  'Jewel',
  'Gemstones on velvet',
  [Color(0xFFC5193D), Color(0xFFFDB500), Color(0xFF10A578), Color(0xFF326AD9), Color(0xFF6816A1), Color(0xFFEF6C22)],
  [Color(0xFFE93954), Color(0xFFFFBD54), Color(0xFF0BC18D), Color(0xFF4C87F8), Color(0xFF8E3BD2), Color(0xFFFF8951)],
  scene: ThemeScene(
    sky: (Color(0xFF8A5CB8), 0.16),
    nightSky: (Color(0xFF3A1A5C), 0.4),
    shelf: (Color(0xFF4A1F2C), 0.55),
  ),
  product: themeJewel,
);

/// Electric colors on a purple night and a black lacquer shelf.
const neonTheme = BallTheme(
  'neon',
  'Neon',
  'Bright night lights',
  [Color(0xFFF2126A), Color(0xFFE0D30C), Color(0xFF1BD980), Color(0xFF049CE4), Color(0xFF8E14DC), Color(0xFFFF781A)],
  [Color(0xFFFE3476), Color(0xFFFDF720), Color(0xFF20FB94), Color(0xFF2AC0FD), Color(0xFFA63DF8), Color(0xFFFE8535)],
  scene: ThemeScene(
    sky: (Color(0xFF7B3FC4), 0.2),
    nightSky: (Color(0xFF3B0A5E), 0.42),
    shelf: (Color(0xFF221E33), 0.75),
  ),
  product: themeNeon,
);

const ballThemes = [candyTheme, pastelTheme, jewelTheme, neonTheme];

BallTheme themeById(String id) => ballThemes.firstWhere((t) => t.id == id, orElse: () => candyTheme);
