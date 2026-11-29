/// The `r` parameter of the link that opened the app, if any.
String? incomingResultParam() => null;

/// The `x` parameter (a friend's reaction), if any.
String? incomingReactionParam() => null;

/// The `join` parameter (a group invite), if any.
String? incomingJoinParam() => null;

/// Removes `?r=...` from the address bar so a reload doesn't re-add it.
void clearIncomingParam() {}
