import 'dart:async';

const bool hasBackgroundThread = false;

Future<T> runInBackground<A, T>(FutureOr<T> Function(A) work, A input) async {
  await breathe();
  return await work(input);
}

/// Yields so the browser can paint a frame before the next chunk of work.
Future<void> breathe() => Future<void>.delayed(const Duration(milliseconds: 4));
