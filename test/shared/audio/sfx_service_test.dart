import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

class _Pool extends Fake implements AudioPool {
  int started = 0;

  @override
  Future<StopFunction> start({double volume = 1.0}) async {
    started++;
    return () async {};
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  setUp(() {
    for (final name in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  // Adding sounds or keeping more players for each brings the crash back.
  test('all the sounds together stay under the audio tracks Android gives an app', () {
    expect(SfxService.mostTracks, lessThan(SfxService.maxTracks));
  });

  test('a burst of sounds is capped, and sound comes back after it', () async {
    final pools = <String, _Pool>{};
    var now = DateTime(2027);
    final sfx = SfxService(
      enabled: () => true,
      pool: (file) async => pools[file] = _Pool(),
      now: () => now,
    );
    addTearDown(sfx.dispose);
    await sfx.warmUp();
    expect(pools.keys.toSet(), SfxService.pooledFiles);
    int started() => pools.values.fold(0, (n, p) => n + p.started);

    for (var i = 0; i < 10; i++) {
      await sfx.play(Sfx.splat);
      await sfx.play(Sfx.heart);
    }
    expect(started(), SfxService.burst);

    now = now.add(const Duration(seconds: 2));
    await sfx.play(Sfx.tap);
    expect(started(), SfxService.burst + 1);
  });
}
