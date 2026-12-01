// Renders every synthesized sound to WAV files so they can be measured and
// listened to outside the app:  dart run tool/render_sounds.dart <out dir>
import 'dart:io';
import 'dart:typed_data';

import 'package:daily_sort/services/sound/ambience.dart';
import 'package:daily_sort/services/sound/kits.dart';
import 'package:daily_sort/services/sound/music.dart';
import 'package:daily_sort/services/sound/synth.dart';

Future<void> main(List<String> args) async {
  final dir = Directory(args.isEmpty ? 'build/sounds' : args.first)..createSync(recursive: true);
  void save(String name, Float32List s, [int rate = sampleRate]) =>
      File('${dir.path}/$name.wav').writeAsBytesSync(toWav(s, rate: rate));
  for (final k in SoundKit.values) {
    for (final (i, f) in scale.indexed) {
      save('${k.name}_note$i', k.note(f));
    }
    for (final (i, f) in k.landFreqs.indexed) {
      save('${k.name}_land$i', k.land(f));
    }
  }
  save('sunrise', synthSunrise());
  save('pop', synthPop());
  save('bump', synthBump());
  for (final (i, f) in const [261.63, 293.66, 329.63, 392.00, 440.00, 523.25, 587.33, 659.25].indexed) {
    save('felt$i', synthFelt(f));
  }
  for (var m = 1; m <= 5; m++) {
    save('roll$m', synthRoll(m));
  }
  save('pad', await synthPadAsync(), padRate);
  for (final a in Ambience.values.where((a) => a != Ambience.off)) {
    save('ambience_${a.name}', synthAmbience(a), ambienceRate);
    final accent = synthAccent(a);
    if (accent != null) save('accent_${a.name}', accent);
  }
}
