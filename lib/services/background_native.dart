import 'dart:async';
import 'dart:isolate';

const bool hasBackgroundThread = true;

/// Runs [work] on [input] in a new isolate.
///
/// [work] must be a top-level or static function (or a tear-off such as
/// `kit.note`), never a closure written inline at the call site: Dart sends
/// a closure together with everything its enclosing function holds, and one
/// unsendable object there (the audio engine, a widget's State) makes the
/// call throw. That is how every sound went silent on iPhone in Dec 2026.
/// Building the closure here keeps only [work] and [input] in it.
Future<T> runInBackground<A, T>(FutureOr<T> Function(A) work, A input) => Isolate.run(() => work(input));

/// Lets frames paint between chunks of long work. On phones the work is
/// already off the UI thread, so this is free.
Future<void> breathe() async {}
