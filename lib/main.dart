import 'dart:async';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'game/game_controller.dart';
import 'services/analytics.dart';
import 'services/cloud_sync.dart';
import 'services/comfort.dart';
import 'services/feedback.dart';
import 'services/link.dart';
import 'services/premium.dart';
import 'services/premium_revenuecat.dart';
import 'services/reminders.dart';
import 'services/sound.dart';
import 'services/storage.dart';
import 'ui/appearance.dart';
import 'ui/game_screen.dart';
import 'ui/outfits.dart';
import 'ui/palette.dart';
import 'ui/perf.dart';
import 'ui/perf_log.dart';
import 'ui/styles.dart';
import 'ui/toast.dart';
import 'ui/warmup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts are bundled in assets/google_fonts: never download them.
  GoogleFonts.config.allowRuntimeFetching = false;
  unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
  final fonts = preloadFonts();
  final storage = await Storage.open();
  // A new iPhone or a reinstall: bring the streak back from iCloud.
  final fromCloud = await CloudSync.restoreIfNew(storage);
  applySoundAndHaptics(storage);
  final outfit = Outfit.byName(storage.outfit);
  Outfit.current = outfit.earned(storage.stats.maxStreak) ? outfit : Outfit.none;
  Haptics.prepare();
  unawaited(Analytics.start(storage));
  unawaited(DailyReminder.reschedule(storage));
  final premium = _premium();
  final appearance = Appearance(storage)..owns = premium.ownsTheme;
  // A purchase or a lapsed subscription can change which theme shows.
  premium.addListener(appearance.systemChanged);
  appearance.systemChanged();
  await fonts;
  // Sounds are built after the first frame, so the board shows first.
  WidgetsBinding.instance.addPostFrameCallback((_) => Sounds.init()); // never awaited
  runApp(
    DailySortApp(
      storage: storage,
      premium: premium,
      appearance: appearance,
      incomingResult: incomingResultParam(),
      restoredFromCloud: fromCloud,
    ),
  );
}

/// Real payments when a RevenueCat key was built in (`--dart-define=
/// RC_IOS_KEY=appl_...`), otherwise the "coming soon" paywall. The web
/// never sells: Plus is bought in the app.
PremiumService _premium() {
  if (const bool.fromEnvironment('PREMIUM')) return UnlockedPremium();
  if (const bool.fromEnvironment('FAKE_STORE')) return FakeStorePremium();
  final key = RevenueCatPremium.keyForPlatform();
  if (key == null) return ComingSoonPremium();
  final store = RevenueCatPremium(key);
  // Connects in the background; until then the store reads as not bought.
  unawaited(store.init());
  return store;
}

/// The largest text size the app follows from the phone's settings.
const double maxTextScale = 1.3;

class DailySortApp extends StatefulWidget {
  final Storage storage;
  final PremiumService premium;
  final Appearance appearance;

  /// A friend's result from the link that opened the app (`?r=...`).
  final String? incomingResult;

  /// The streak and stats just came back from iCloud (say so once).
  final bool restoredFromCloud;
  const DailySortApp({
    super.key,
    required this.storage,
    required this.premium,
    required this.appearance,
    this.incomingResult,
    this.restoredFromCloud = false,
  });

  @override
  State<DailySortApp> createState() => _DailySortAppState();
}

class _DailySortAppState extends State<DailySortApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.appearance.addListener(_changed);
    if (widget.restoredFromCloud) WidgetsBinding.instance.addPostFrameCallback((_) => _toastCloud());
  }

  final _messenger = GlobalKey<ScaffoldMessengerState>();
  DateTime? _leftAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) GameController.flushAll();
    if (state == AppLifecycleState.paused) {
      GameController.flushAll();
      _leftAt = DateTime.now();
      unawaited(Analytics.flush());
      unawaited(CloudSync.push(widget.storage));
    } else if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      if (left != null && DateTime.now().difference(left) > const Duration(minutes: 5)) Analytics.newSession();
      unawaited(DailyReminder.reschedule(widget.storage));
      unawaited(_checkCloud());
    }
  }

  /// iCloud can arrive a little after the first launch on a new phone.
  Future<void> _checkCloud() async {
    if (await CloudSync.restoreIfNew(widget.storage) && mounted) {
      _restored();
      _toastCloud();
    }
  }

  void _toastCloud() {
    final s = widget.storage.stats;
    _messenger.currentState?.showSnackBar(
      cozyToast(
        'Welcome back! Your ${s.solved} solves${s.streak > 0 ? ' and your ${s.streak}-day streak' : ''} came back from iCloud.',
        icon: Icons.cloud_done_rounded,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.appearance.removeListener(_changed);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => widget.appearance.systemChanged();

  @override
  void didChangeAccessibilityFeatures() => widget.appearance.systemChanged();

  bool _incomingUsed = false;

  /// A new key starts the game screen fresh.
  Key _screenKey = UniqueKey();

  /// A backup was restored: apply its settings and start over with its data.
  void _restored() {
    applySoundAndHaptics(widget.storage);
    Sounds.setAmbience(Sounds.ambience);
    Sounds.setMusic(Sounds.music);
    widget.appearance.reload();
    setState(() {
      _screenKey = UniqueKey();
      _incomingUsed = true;
    });
  }

  void _changed() {
    setState(() {});
    // Many widgets read the palette directly, some of them const: redraw all.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) rebuildEverything(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Palette.gold,
        brightness: Palette.dark ? Brightness.dark : Brightness.light,
        surface: Palette.background,
      ),
      scaffoldBackgroundColor: Palette.background,
      // Calm iPhone-style toggles: a white knob on a soft track, green when on.
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Hue.green.strong : Palette.inkSoft.withValues(alpha: 0.35),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbIcon: const WidgetStatePropertyAll(null),
      ),
    );
    return ValueListenableBuilder(
      valueListenable: showPerformance,
      builder: (context, perf, _) => MaterialApp(
        title: 'Daily Sort',
        scaffoldMessengerKey: _messenger,
        showPerformanceOverlay: perf,
        // Bigger iPhone text sizes are honored up to 1.3x: beyond that the
        // board and its labels would no longer fit a phone screen.
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: maxTextScale,
          child: Stack(children: [child!, if (perf) const PerfLogPanel()]),
        ),
        debugShowCheckedModeBanner: false,
        theme: base.copyWith(textTheme: bundledWeights(GoogleFonts.nunitoTextTheme(base.textTheme))),
        home: GameScreen(
          key: _screenKey,
          onRestored: _restored,
          storage: widget.storage,
          premium: widget.premium,
          appearance: widget.appearance,
          incomingResult: _incomingUsed ? null : widget.incomingResult,
        ),
      ),
    );
  }
}

/// Material's buttons, tabs and labels ask for a medium weight (500), which
/// isn't bundled: they fell back to the phone's default font. Medium and
/// lighter weights become the bundled SemiBold and Regular.
TextTheme bundledWeights(TextTheme t) {
  TextStyle? fix(TextStyle? s) {
    final w = s?.fontWeight;
    if (s == null || w == null) return s;
    if (w == FontWeight.w500) return s.merge(GoogleFonts.nunito(fontWeight: FontWeight.w600));
    if (w.value < 400) return s.merge(GoogleFonts.nunito(fontWeight: FontWeight.w400));
    return s;
  }

  return t.copyWith(
    displayLarge: fix(t.displayLarge),
    displayMedium: fix(t.displayMedium),
    displaySmall: fix(t.displaySmall),
    headlineLarge: fix(t.headlineLarge),
    headlineMedium: fix(t.headlineMedium),
    headlineSmall: fix(t.headlineSmall),
    titleLarge: fix(t.titleLarge),
    titleMedium: fix(t.titleMedium),
    titleSmall: fix(t.titleSmall),
    bodyLarge: fix(t.bodyLarge),
    bodyMedium: fix(t.bodyMedium),
    bodySmall: fix(t.bodySmall),
    labelLarge: fix(t.labelLarge),
    labelMedium: fix(t.labelMedium),
    labelSmall: fix(t.labelSmall),
  );
}
