import 'package:material_ui/material_ui.dart';

import '../services/links.dart';
import '../services/premium.dart';
import '../services/reminders.dart';
import '../services/storage.dart';
import 'archive.dart';
import 'palette.dart';
import 'sheets.dart';
import 'squish.dart';
import 'toast.dart';

/// The Daily Sort+ paywall. Today's puzzle is always free; Plus is for the
/// archive and the extras. It only opens when the player taps something
/// that needs Plus, never by itself.
class PaywallSheet extends StatefulWidget {
  final PremiumService premium;
  final Storage storage;
  const PaywallSheet({super.key, required this.premium, required this.storage});

  @override
  State<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<PaywallSheet> {
  Product _plan = yearlyPlan;
  bool _busy = false;
  bool _waitlisted = false;

  Future<void> _buy() async {
    if (_busy) return;
    final premium = widget.premium;
    if (!premium.canPurchase) {
      await widget.storage.addPremiumInterest();
      setState(() => _waitlisted = true);
      return;
    }
    setState(() => _busy = true);
    final ok = await premium.purchase(_plan);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    // A trial started: remind two days before it turns into a paid plan.
    final ends = premium.trialEnds;
    if (ends != null) await TrialReminder.schedule(ends);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    await widget.premium.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    if (widget.premium.isPremium) {
      Navigator.pop(context, true);
    } else {
      showToast(context, 'No Daily Sort+ purchase found on this account.', icon: Icons.info_outline_rounded);
    }
  }

  String get _buttonLabel {
    if (_busy) return 'One moment…';
    if (_plan.kind == ProductKind.lifetime) return 'Unlock forever';
    return _plan.trialDays > 0 ? 'Start ${_plan.trialDays}-day free trial' : 'Subscribe';
  }

  String get _terms {
    final price = widget.premium.priceOf(_plan);
    if (_plan.kind == ProductKind.lifetime) return 'Pay $price once. Yours to keep, no subscription.';
    if (_plan.trialDays > 0) {
      return 'Free for ${_plan.trialDays} days, then $price/${_plan.period}. '
          'We\'ll remind you 2 days before the trial ends. Cancel anytime.';
    }
    return '$price/${_plan.period}. Cancel anytime.';
  }

  @override
  Widget build(BuildContext context) {
    final premium = widget.premium;
    Widget perk(String emoji, String title, String sub) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Palette.background, borderRadius: BorderRadius.circular(14)),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Palette.ink),
                ),
                Text(
                  sub,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Palette.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final small = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.inkSoft);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 92,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final (i, label) in const [(0, 'Mon'), (1, 'Tue'), (2, 'Wed')])
                Transform.translate(
                  offset: Offset((i - 1) * 74.0, i == 1 ? -4 : 6),
                  child: Transform.rotate(
                    angle: (i - 1) * 0.12,
                    child: Container(
                      width: 92,
                      height: 72,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Palette.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Palette.gold, width: 1.5),
                        boxShadow: const [BoxShadow(color: Color(0x33241A10), blurRadius: 8, offset: Offset(0, 3))],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(label, style: Palette.display(size: 18)),
                          const SizedBox(height: 4),
                          const StarRow(count: 3, size: 14),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text('Daily Sort+', textAlign: TextAlign.center, style: Palette.display(size: 32)),
        Text(
          'Today\'s puzzle is always free. Plus keeps every day.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 14),
        perk('🗓️', 'The whole archive', 'Every past puzzle, any time, at your pace'),
        perk('💡', 'Unlimited hints', 'One free hint a day for everyone, as many as you like with Plus'),
        perk('🧠', 'Hard Unwind puzzles', '5 colors and locked tubes, as many as you like'),
        perk('🎨', 'Every marble theme', 'Pastel, Jewel and Neon, and the ones that come next'),
        perk('🎄', 'The advent calendar', '24 cozy winter puzzles, Dec 1 to 24'),
        perk('👨‍👩‍👧', 'Share with your family', 'One plan covers up to 6 people with Family Sharing'),
        perk('💛', 'No ads, ever', 'Keeps Daily Sort calm, and keeps a tiny studio going'),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final p in premiumPlans) ...[
              if (p != premiumPlans.first) const SizedBox(width: 8),
              Expanded(
                child: _PlanCard(
                  plan: p,
                  price: premium.priceOf(p),
                  selected: p == _plan,
                  onTap: () => setState(() => _plan = p),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _waitlisted
              ? Container(
                  key: const ValueKey('wait'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F7F1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2EC4A0), width: 1.5),
                  ),
                  child: const Text(
                    'Daily Sort+ is sold in the iPhone app. '
                    'Here on the web, the last few days of the archive are free for everyone.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w800, color: Palette.navy),
                  ),
                )
              : SizedBox(
                  key: const ValueKey('buy'),
                  width: double.infinity,
                  child: BigButton(label: _buttonLabel, onTap: _buy),
                ),
        ),
        const SizedBox(height: 8),
        Text(_terms, textAlign: TextAlign.center, style: small),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (premium.canPurchase)
              TextButton(
                onPressed: _busy ? null : _restore,
                child: Text('Restore purchases', style: small.copyWith(fontWeight: FontWeight.w800)),
              ),
            TextButton(
              onPressed: () => openLink(termsUrl),
              child: Text('Terms of Use', style: small),
            ),
            TextButton(
              onPressed: () => openLink(privacyUrl),
              child: Text('Privacy', style: small),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  final Product plan;
  final String price;
  final bool selected;
  final VoidCallback onTap;
  const _PlanCard({required this.plan, required this.price, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final per = plan.period == null ? 'once' : 'per ${plan.period}';
    return Semantics(
      button: true,
      selected: selected,
      label: '${plan.label}, $price $per${plan.trialDays > 0 ? ', ${plan.trialDays}-day free trial' : ''}',
      excludeSemantics: true,
      child: Squish(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
            decoration: BoxDecoration(
              color: selected ? Palette.picked : Palette.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? Palette.gold : Palette.line, width: selected ? 2.5 : 1.5),
            ),
            child: Column(
              children: [
                Text(
                  plan.label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.inkSoft),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(price, style: Palette.display(size: 22)),
                ),
                Text(
                  per,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.inkSoft),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: plan.badge == null ? Colors.transparent : Palette.ink,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    plan.badge ?? ' ',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Palette.onInk),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
