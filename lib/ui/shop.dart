import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/premium.dart';
import '../services/sound/kits.dart';
import '../services/storage.dart';
import 'appearance.dart';
import 'archive.dart';
import 'outfits.dart';
import 'palette.dart';
import 'squish.dart';
import 'styles.dart';
import 'themes.dart';
import 'toast.dart';

/// Extras you buy once: ball themes, the advent calendar, and a tip jar.
/// All cosmetic: nothing here makes a puzzle easier.
class ShopSheet extends StatefulWidget {
  final PremiumService premium;
  final Appearance appearance;
  final VoidCallback onPlus;
  final VoidCallback onAdvent;
  const ShopSheet({
    super.key,
    required this.premium,
    required this.appearance,
    required this.onPlus,
    required this.onAdvent,
  });

  @override
  State<ShopSheet> createState() => _ShopSheetState();
}

class _ShopSheetState extends State<ShopSheet> {
  String? _buying;

  @override
  void initState() {
    super.initState();
    widget.premium.addListener(_changed);
  }

  @override
  void dispose() {
    widget.premium.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<bool> _buy(Product p) async {
    final premium = widget.premium;
    if (!premium.canPurchase) {
      showToast(context, 'Extras are sold in the iPhone app.', icon: Icons.phone_iphone_rounded);
      return false;
    }
    setState(() => _buying = p.id);
    final ok = await premium.purchase(p);
    if (!mounted) return ok;
    setState(() => _buying = null);
    if (!ok) toastPurchaseFailed(context, premium);
    return ok;
  }

  Future<void> _theme(BallTheme t) async {
    final pack = t.product;
    if (pack != null && !widget.premium.ownsTheme(pack.id)) {
      if (!await _buy(pack)) return;
    }
    widget.appearance.setBallTheme(t.id);
    if (mounted) setState(() {});
  }

  Future<void> _tip(Product p) async {
    if (!await _buy(p) || !mounted) return;
    showToast(context, 'Thank you! That really helps. 💛', icon: Icons.favorite_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final premium = widget.premium;
    final note = Styles.small;
    Widget heading(String t) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(t, style: Palette.display(size: 20)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Extras', textAlign: TextAlign.center, style: Palette.display()),
        Text(
          'Just for looks and fun. Nothing here makes a puzzle easier.',
          textAlign: TextAlign.center,
          style: note.copyWith(fontSize: 14),
        ),
        const SizedBox(height: 14),
        heading('Marble themes'),
        if (Palette.colorblind)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Colorblind mode is on, so its own colors show on the board.', style: note),
          ),
        for (final t in ballThemes)
          _ThemeRow(
            theme: t,
            inUse: widget.appearance.ballTheme == t.id || (t == candyTheme && Palette.themeId == 'candy'),
            owned: t.product == null || premium.ownsTheme(t.product!.id),
            price: t.product == null ? '' : premium.priceOf(t.product!),
            busy: _buying == t.product?.id,
            onTap: () => _theme(t),
          ),
        if (!premium.isPremium)
          TextButton(
            onPressed: widget.onPlus,
            child: Text(
              'Every theme comes with Daily Sort+',
              style: note.copyWith(fontWeight: FontWeight.w800, color: Palette.ink),
            ),
          ),
        const SizedBox(height: 10),
        heading('Marble outfits'),
        Text('Earned with your streak, free, and yours to keep.', style: note.copyWith(fontSize: 14)),
        const SizedBox(height: 8),
        _Outfits(storage: widget.appearance.storage, onChanged: () => setState(() {})),
        const SizedBox(height: 10),
        heading('Advent calendar'),
        _Card(
          title: '24 winter puzzles',
          sub: premium.hasAdvent
              ? 'Yours. A new door opens every day, Dec 1 to 24.'
              : 'A cozy puzzle a day, Dec 1 to 24. Door 1 is free. '
                    '${premium.priceOf(adventPack)} once, or included with Daily Sort+.',
          action: 'Open',
          onTap: widget.onAdvent,
        ),
        const SizedBox(height: 10),
        heading('Tip jar'),
        Text(
          'Daily Sort is made by one person, with no ads. If it brightens your day, a tip keeps it going.',
          style: note.copyWith(fontSize: 14),
        ),
        const SizedBox(height: 10),
        if (premium.isSupporter)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('You\'re a supporter. Thank you!', textAlign: TextAlign.center, style: Styles.title),
          ),
        Row(
          children: [
            for (final (i, t) in tipProducts.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _TipButton(
                  icon: i == 0 ? Icons.coffee_rounded : Icons.cake_rounded,
                  label: t.label,
                  price: premium.priceOf(t),
                  busy: _buying == t.id,
                  onTap: () => _tip(t),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ThemeRow extends StatelessWidget {
  final BallTheme theme;
  final bool inUse, owned, busy;
  final String price;
  final VoidCallback onTap;
  const _ThemeRow({
    required this.theme,
    required this.inUse,
    required this.owned,
    required this.price,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final action = inUse ? 'In use' : (owned ? 'Use' : (busy ? '…' : price));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: !inUse,
        label:
            '${theme.name} theme, ${theme.blurb}, ${SoundKit.byTheme(theme.id).instrument.toLowerCase()} sounds. $action',
        excludeSemantics: true,
        child: Squish(
          child: Material(
            color: inUse ? Palette.picked : Palette.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.card),
              side: BorderSide(color: inUse ? Palette.goldEdge : Palette.line, width: 2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.card),
              onTap: inUse ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    for (final c in theme.colorsFor(dark: Palette.dark).take(6))
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(right: 2),
                        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(theme.name, style: Styles.title),
                          // The dot stays with the words before it and the
                          // sound's name stays whole, so lines break cleanly.
                          Text(
                            '${theme.blurb}\u00A0· ${SoundKit.byTheme(theme.id).instrument.replaceAll(' ', '\u00A0')}',
                            style: Styles.tiny,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: inUse ? Colors.transparent : (owned ? Palette.card : Palette.ink),
                        borderRadius: BorderRadius.circular(Radii.medium),
                        border: Border.all(color: inUse ? Palette.goldEdge : Palette.line),
                      ),
                      child: Text(
                        action,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: inUse ? Palette.ink : (owned ? Palette.ink : Palette.onInk),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final String title, sub, action;
  final VoidCallback onTap;
  const _Card({required this.title, required this.sub, required this.action, required this.onTap});

  @override
  Widget build(BuildContext context) => PlusBanner(text: '$title\n$sub', onTap: onTap);
}

class _TipButton extends StatelessWidget {
  final IconData icon;
  final String label, price;
  final bool busy;
  final VoidCallback onTap;
  const _TipButton({
    required this.icon,
    required this.label,
    required this.price,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Squish(
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.ink,
        minimumSize: const Size(0, 60),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        side: BorderSide(color: Palette.tubeStroke, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      onPressed: busy ? null : onTap,
      child: busy
          ? const Text('…')
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: Hue.coral.icon),
                    const SizedBox(width: 6),
                    Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                  ],
                ),
                Text(price, style: Styles.small),
              ],
            ),
    ),
  );
}

/// Pick what the ball buddies wear; locked ones say what earns them.
class _Outfits extends StatelessWidget {
  final Storage storage;
  final VoidCallback onChanged;
  const _Outfits({required this.storage, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final best = storage.stats.maxStreak;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in Outfit.values)
          _OutfitChip(
            outfit: o,
            earned: o.earned(best),
            inUse: Outfit.current == o,
            onTap: () {
              if (!o.earned(best)) {
                showToast(
                  context,
                  'Reach a ${o.days}-day streak to earn the ${o.label.toLowerCase()}.',
                  icon: Icons.local_fire_department_rounded,
                );
                return;
              }
              Outfit.current = o;
              unawaited(storage.setOutfit(o.name));
              onChanged();
            },
          ),
      ],
    );
  }
}

class _OutfitChip extends StatelessWidget {
  final Outfit outfit;
  final bool earned, inUse;
  final VoidCallback onTap;
  const _OutfitChip({required this.outfit, required this.earned, required this.inUse, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: inUse,
      label: earned ? outfit.label : '${outfit.label}, earned at a ${outfit.days}-day streak',
      excludeSemantics: true,
      child: Squish(
        child: Material(
          color: inUse ? Palette.picked : Palette.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.medium),
            side: BorderSide(color: inUse ? Palette.goldEdge : Palette.line, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.medium),
            onTap: inUse ? null : onTap,
            child: SizedBox(
              width: 76,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                child: Column(
                  children: [
                    Opacity(
                      opacity: earned ? 1 : 0.35,
                      child: CustomPaint(size: const Size(44, 50), painter: _OutfitPreview(outfit)),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        outfit == Outfit.none
                            ? 'None'
                            : earned
                            ? outfit.label.split(' ').last
                            : '🔒 ${outfit.days} days',
                        maxLines: 1,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Palette.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain golden marble wearing [outfit].
class _OutfitPreview extends CustomPainter {
  final Outfit outfit;
  _OutfitPreview(this.outfit);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.36;
    canvas.translate(size.width / 2, size.height - r * 1.15);
    canvas.drawCircle(Offset.zero, r, Paint()..color = Palette.balls[1]);
    final eye = Paint()..color = const Color(0xE61B1B2F);
    canvas.drawCircle(Offset(-r * 0.3, -r * 0.08), r * 0.1, eye);
    canvas.drawCircle(Offset(r * 0.3, -r * 0.08), r * 0.1, eye);
    outfit.paint(canvas, r);
  }

  @override
  bool shouldRepaint(_OutfitPreview old) => old.outfit != outfit;
}
