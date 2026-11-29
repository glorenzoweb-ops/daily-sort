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
