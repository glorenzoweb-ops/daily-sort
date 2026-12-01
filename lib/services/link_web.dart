import 'package:web/web.dart' as web;

import 'log.dart';

/// The `r` parameter of the link that opened the app, if any.
String? incomingResultParam() {
  try {
    return Uri.base.queryParameters['r'];
  } catch (_) {
    return null;
  }
}

/// The `x` parameter (a friend's reaction to your result), if any.
String? incomingReactionParam() {
  try {
    return Uri.base.queryParameters['x'];
  } catch (_) {
    return null;
  }
}

/// The `join` parameter (an invite to a group), if any.
String? incomingJoinParam() {
  try {
    return Uri.base.queryParameters['join'];
  } catch (_) {
    return null;
  }
}

/// Removes `?r=...` from the address bar so a reload doesn't re-add it.
void clearIncomingParam() {
  try {
    final u = Uri.base;
    if (!['r', 'x', 'join'].any(u.queryParameters.containsKey)) return;
    final q = Map<String, String>.of(u.queryParameters)
      ..remove('r')
      ..remove('x')
      ..remove('join');
    final query = q.isEmpty ? '' : '?${Uri(queryParameters: q).query}';
    final clean = '${u.path}$query${u.hasFragment ? '#${u.fragment}' : ''}';
    web.window.history.replaceState(null, '', clean);
  } catch (e) {
    logQuietly('link_web', e);
  }
}
