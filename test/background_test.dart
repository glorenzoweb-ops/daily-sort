import 'dart:io';
import 'dart:isolate';

import 'package:daily_sort/services/background.dart';
import 'package:daily_sort/services/sound/kits.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the audio engine once it has started: it holds a Future
/// (its start-up) and a port, neither of which an isolate can be sent.
class _Engine {
  final port = ReceivePort();
  final Future<void> ready = Future.value();
}

int _double(int n) => n * 2;

void main() {
  test('background work runs even when the caller holds something unsendable', () async {
    final engine = _Engine();
    Future<void> touch() => engine.ready;
    await touch();
    // The old way (an inline closure written here) carried [engine] along
    // and threw "object is unsendable".
    await expectLater(Isolate.run(() => _double(engine.port.hashCode)), throwsArgumentError);
    // Every sound used to be built like this, with the engine in scope:
    // the isolate refused it and the app had no sound at all.
    final note = await runInBackground(SoundKit.candy.note, 523.25);
    expect(note, isNotEmpty);
    expect(await runInBackground(_double, 21), 42);
    engine.port.close();
  });

  test('no inline closures are sent to the background', () {
    // An inline closure carries its whole enclosing scope into the isolate.
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && RegExp(r'runInBackground\(\s*(\(|async)').hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
