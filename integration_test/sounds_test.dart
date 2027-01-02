import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

/// Every sound the app has, each thrown several times at once, as a busy room does over an
/// evening. On Android a sound that was played keeps its audio track, the phone has a limited
/// number of them, and going over it closes the app.
///
///     flutter test integration_test/sounds_test.dart -d emulator-5554
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a long evening of sounds does not close the app', (tester) async {
    var look = LammaLook.classic;
    final sfx = SfxService(enabled: () => true, look: () => look);
    addTearDown(sfx.dispose);
    await sfx.warmUp();
    for (var round = 0; round < 2; round++) {
      for (look in LammaLook.values) {
        for (final sound in Sfx.values.where((s) => s.pooled)) {
          for (var i = 0; i < 5; i++) {
            await sfx.play(sound, volume: 0.2);
          }
          await Future<void>.delayed(const Duration(milliseconds: 1900));
        }
      }
    }
    await sfx.play(Sfx.podium, volume: 0.2);
    await Future<void>.delayed(const Duration(seconds: 2));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
