import 'package:flutter/foundation.dart';

/// For errors the app can safely carry on after (a sound that didn't
/// preload, a share sheet the browser refused): the player sees nothing,
/// but a debug run says what happened and where, instead of swallowing it.
void logQuietly(String where, Object error) {
  if (kDebugMode) debugPrint('[$where] $error');
}
