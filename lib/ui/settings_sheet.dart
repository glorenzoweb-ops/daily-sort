import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/analytics.dart';
import '../services/backup.dart';
import '../services/feedback.dart';
import '../services/sound.dart';
import '../services/sound/ambience.dart';
import '../services/storage.dart';
import 'palette.dart';
import 'squish.dart';
import '../services/reminders.dart';
import '../services/share.dart';
import 'appearance.dart';
import 'sheets.dart';
import 'toast.dart';

/// Look (light or dark, colorblind mode) and sound (soundscape, music, notes).
class SettingsSheet extends StatefulWidget {
  final Storage storage;
  final Appearance appearance;
  final VoidCallback onChanged;

  /// A backup code was restored.
  final VoidCallback? onRestored;

  /// Opens ball themes and the other extras.
  final VoidCallback? onShop;
  const SettingsSheet({
    super.key,
    required this.storage,
    required this.appearance,
    required this.onChanged,
    this.onRestored,
    this.onShop,
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  void _pick(Ambience a) {
    Sounds.setAmbience(a);
    widget.storage.setAmbience(a.name);
    setState(() {});
    widget.onChanged();
  }

  TextStyle get _title => TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Palette.ink);
  TextStyle get _note => TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Palette.inkSoft);

  Widget _switch(String title, String? subtitle, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: Text(title, style: _title),
    subtitle: subtitle == null ? null : Text(subtitle, style: _note),
    value: value,
    activeThumbColor: Palette.gold,
    onChanged: (v) {
      onChanged(v);
      setState(() {});
      widget.onChanged();
    },
  );

  /// A volume slider, 0..1.
  Widget _volume(IconData icon, String label, double value, ValueChanged<double> onChanged, {bool enabled = true}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 22, color: enabled ? Palette.ink : Palette.inkSoft.withValues(alpha: 0.5)),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: _title.copyWith(
                fontSize: 14,
                color: enabled ? Palette.ink : Palette.inkSoft.withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(
            child: Slider(
              value: value,
              activeColor: Palette.gold,
              inactiveColor: Palette.line,
              semanticFormatterCallback: (v) => '$label ${(v * 100).round()}%',
              onChanged: enabled
                  ? (v) {
                      onChanged(v);
                      setState(() {});
                    }
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _reminderSwitch() {
    final m = reminderMinute(widget.storage.playMinutes);
    final at = TimeOfDay(hour: m ~/ 60, minute: m % 60).format(context);
    return _switch('Daily reminder', 'A nudge around $at, when you usually play', widget.storage.dailyReminder, (
      v,
    ) async {
      if (v) {
        final ok = await DailyReminder.enable(widget.storage);
        Analytics.send('Reminder.on', {'from': 'settings', 'allowed': ok});
        if (!ok && mounted) {
          showToast(
            context,
            'Notifications are off for Daily Sort. Turn them on in the phone\'s Settings.',
            icon: Icons.notifications_off_rounded,
          );
        }
      } else {
        await DailyReminder.disable(widget.storage);
        Analytics.send('Reminder.off');
      }
      if (mounted) setState(() {});
    });
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, textAlign: TextAlign.center, style: Palette.display(size: 22)),
  );

  Future<void> _saveBackup() async {
    final code = Backup.of(widget.storage).encode();
    final r = await shareResult(backupMessage(code));
    if (!mounted) return;
    if (r == ShareOutcome.copied) {
      showToast(
        context,
        'Backup code copied. Keep it in your notes, or send it to your new phone.',
        icon: Icons.content_copy_rounded,
      );
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _RestoreDialog(storage: widget.storage),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).pop();
    widget.onRestored?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Settings', textAlign: TextAlign.center, style: Palette.display()),
        const SizedBox(height: 16),
        _ThemePicker(
          value: widget.appearance.choice,
          onChanged: (c) {
            widget.appearance.setChoice(c);
            setState(() {});
          },
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text('True black', style: _title),
          value: widget.appearance.trueBlack,
          activeThumbColor: Palette.gold,
          onChanged: (v) {
            widget.appearance.setTrueBlack(v);
            setState(() {});
          },
        ),
        Text(
          widget.appearance.choice == ThemeChoice.light
              ? 'Pure black in dark mode, for OLED screens. Pick Dark or Auto to see it.'
              : 'Pure black in dark mode. On OLED screens those pixels switch off, which saves battery.',
          style: _note,
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text('Colorblind mode', style: _title),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                for (var i = 0; i < 6; i++) Padding(padding: const EdgeInsets.only(right: 6), child: _BallChip(i)),
              ],
            ),
          ),
          value: widget.appearance.colorblind,
          activeThumbColor: Palette.gold,
          onChanged: (v) {
            widget.appearance.setColorblind(v);
            setState(() {});
          },
        ),
        Text('Easier-to-tell colors, and a shape on every marble.', style: _note),
        if (widget.onShop != null) ...[
          const SizedBox(height: 10),
          SmallButton(label: 'Marble themes and extras', icon: Icons.palette_rounded, onTap: widget.onShop!),
        ],
        Divider(height: 32, color: Palette.line),
        _heading('Sound'),
        Text(
          'Pick a soundscape. It softens as your tubes fill.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.inkSoft),
        ),
        const SizedBox(height: 18),
        // Three per row; a shorter last row sits in the middle, not with a gap.
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 20) / 3;
            return Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final a in Ambience.values)
                  SizedBox(
                    width: w,
                    height: w / 1.25,
                    child: Squish(
                      child: _AmbienceTile(ambience: a, selected: Sounds.ambience == a, onTap: () => _pick(a)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _switch('Calm music', 'A soft pad and a wandering kalimba, never the same twice', Sounds.music, (v) {
          Sounds.setMusic(v);
          widget.storage.setMusic(v);
        }),
        const SizedBox(height: 8),
        _volume(Icons.music_note_rounded, 'Pours', Sounds.effectsLevel, (v) {
          Sounds.setEffectsLevel(v);
          widget.storage.setVolume('effects', v);
          widget.storage.setSound(v > 0);
        }),
        _volume(Icons.waves_rounded, 'Soundscape', Sounds.ambienceLevel, (v) {
          Sounds.setAmbienceLevel(v);
          widget.storage.setVolume('ambience', v);
        }, enabled: Sounds.ambience != Ambience.off),
        _volume(Icons.piano_rounded, 'Music', Sounds.musicLevel, (v) {
          Sounds.setMusicLevel(v);
          widget.storage.setVolume('music', v);
        }, enabled: Sounds.music),
        Text(
          'On iPhone, turn off the silent switch to hear sound.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Palette.inkSoft),
        ),
        Divider(height: 32, color: Palette.line),
        _heading('Comfort'),
        _switch('Vibration', 'A soft tap when you pick and pour', Haptics.enabled, (v) {
          Haptics.enabled = v;
          widget.storage.setHaptics(v);
          if (v) Haptics.select();
        }),
        _switch(
          'Reduce motion',
          'No confetti, shaking or bouncing, and a still sky',
          widget.appearance.reduceMotion,
          widget.appearance.setReduceMotion,
        ),
        _switch(
          'Share results as words',
          'No emoji squares, so screen readers read it nicely',
          plainShareOn(context, widget.storage),
          widget.storage.setPlainShare,
        ),
        if (!kIsWeb) _reminderSwitch(),
        if (!kIsWeb)
          _switch(
            'Help improve Daily Sort',
            'Send anonymous counts, like how many solve today\'s puzzle. Never your name or what you type.',
            widget.storage.analyticsOn,
            (v) {
              if (!v) {
                Analytics.send('Analytics.off');
                Analytics.flush();
                Analytics.stopped();
              }
              widget.storage.setAnalytics(v);
            },
          ),
        Divider(height: 32, color: Palette.line),
        _heading('New phone?'),
        Text(
          'Save a backup code to move your streak, stats and history to another phone or browser. Paste it there with Restore.',
          textAlign: TextAlign.center,
          style: _note.copyWith(fontSize: 14),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SmallButton(label: 'Save code', icon: Icons.save_alt_rounded, onTap: _saveBackup),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SmallButton(label: 'Restore', icon: Icons.restore_rounded, onTap: _restore),
            ),
          ],
        ),
      ],
    );
  }
}

/// Paste a backup code, see what's in it, and restore it.
class _RestoreDialog extends StatefulWidget {
  final Storage storage;
  const _RestoreDialog({required this.storage});

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final _text = TextEditingController();
  Backup? _backup;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) => setState(() => _backup = Backup.parse(v));

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final v = data?.text ?? '';
    _text.text = v;
    _changed(v);
  }

  Future<void> _go() async {
    final b = _backup;
    if (b == null) return;
    setState(() => _busy = true);
    await b.restoreTo(widget.storage);
    if (mounted) Navigator.of(context).pop(true);
  }

  String _summary(Stats s) {
    final days = s.streak == 1 ? '1-day' : '${s.streak}-day';
    return '${s.solved} solved · $days streak · best ${s.maxStreak}';
  }

  @override
  Widget build(BuildContext context) {
    final b = _backup;
    final here = widget.storage.stats;
    final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink);
    return AlertDialog(
      backgroundColor: Palette.card,
      title: Text('Restore from a code', style: Palette.display(size: 22)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _text,
            onChanged: _changed,
            maxLines: 3,
            style: TextStyle(fontSize: 13, color: Palette.ink),
            decoration: InputDecoration(
              hintText: 'Paste your backup code (it starts with DS1-)',
              hintStyle: TextStyle(color: Palette.inkSoft),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Paste',
                icon: Icon(Icons.content_paste_rounded, color: Palette.ink),
                onPressed: _paste,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (b != null) ...[
            Text('In the code: ${_summary(b.stats)}', style: style),
            const SizedBox(height: 4),
            Text('On this device: ${_summary(here)}', style: style.copyWith(color: Palette.inkSoft)),
            const SizedBox(height: 8),
            Text(
              'Restoring replaces the progress and settings on this device.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Palette.inkSoft),
            ),
          ] else if (_text.text.trim().isNotEmpty)
            const Text(
              "That doesn't look like a backup code. Copy the whole code and try again.",
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Palette.danger),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: TextStyle(color: Palette.inkSoft, fontWeight: FontWeight.w800),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Palette.gold, foregroundColor: Palette.navy),
          onPressed: b == null || _busy ? null : _go,
          child: const Text('Restore', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

class _AmbienceTile extends StatelessWidget {
  final Ambience ambience;
  final bool selected;
  final VoidCallback onTap;
  const _AmbienceTile({required this.ambience, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Palette.picked : Palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? Palette.gold : Palette.line, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(ambienceEmoji(ambience), style: const TextStyle(fontSize: 26)),
            const SizedBox(height: 4),
            Text(
              ambienceLabel(ambience),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Palette.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// Auto / Light / Dark.
class _ThemePicker extends StatelessWidget {
  final ThemeChoice value;
  final ValueChanged<ThemeChoice> onChanged;
  const _ThemePicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(ThemeChoice c, IconData icon, String label) {
      final on = c == value;
      return Expanded(
        child: Squish(
          child: Material(
            color: on ? Palette.picked : Palette.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: on ? Palette.gold : Palette.line, width: 2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onChanged(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Icon(icon, color: Palette.ink, size: 22),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Palette.ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        seg(ThemeChoice.auto, Icons.brightness_auto_rounded, 'Auto'),
        const SizedBox(width: 8),
        seg(ThemeChoice.light, Icons.wb_sunny_rounded, 'Light'),
        const SizedBox(width: 8),
        seg(ThemeChoice.dark, Icons.dark_mode_rounded, 'Dark'),
      ],
    );
  }
}

/// A small ball in the current colors (with its shape in colorblind mode).
class _BallChip extends StatelessWidget {
  final int color;
  const _BallChip(this.color);

  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(22, 22), painter: _BallChipPainter(color));
}

class _BallChipPainter extends CustomPainter {
  final int color;
  final bool shape;
  final String key;
  _BallChipPainter(this.color) : shape = Palette.colorblind, key = Palette.ballsKey;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, size.width / 2, Paint()..color = Palette.balls[color]);
    if (shape) {
      paintBallShape(
        canvas,
        c,
        size.width * 0.42,
        Palette.shapes[color],
        Colors.white,
        Palette.navy.withValues(alpha: 0.6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BallChipPainter old) => old.color != color || old.shape != shape || old.key != key;
}
