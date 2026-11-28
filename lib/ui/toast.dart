import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// The one style for every short message at the bottom of the screen: a
/// floating navy card with rounded corners, an icon (or any small picture)
/// on the left and bold white text.
SnackBar cozyToast(
  String text, {
  IconData? icon,
  Widget? leading,
  Color color = Palette.navy,
  Duration duration = const Duration(seconds: 4),
  SnackBarAction? action,
}) {
  final lead = leading ?? (icon == null ? null : Icon(icon, color: Colors.white, size: 22));
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: color,
    duration: duration,
    elevation: 6,
    margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    content: Row(
      children: [
        if (lead != null) ...[lead, const SizedBox(width: 12)],
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Colors.white, height: 1.25),
          ),
        ),
      ],
    ),
    action: action,
    persist: false,
  );
}

/// A gold action button on a toast.
SnackBarAction toastAction(String label, VoidCallback onPressed) =>
    SnackBarAction(label: label, textColor: Palette.gold, onPressed: onPressed);

/// Shows [cozyToast], replacing the one already showing.
void showToast(
  BuildContext context,
  String text, {
  IconData? icon,
  Widget? leading,
  Color color = Palette.navy,
  Duration duration = const Duration(seconds: 4),
  SnackBarAction? action,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(cozyToast(text, icon: icon, leading: leading, color: color, duration: duration, action: action));
}
