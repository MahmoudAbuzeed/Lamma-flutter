import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/providers/core_providers.dart';

part 'sfx_service.g.dart';

/// Named UI sounds in `assets/sfx/`. Short hits are pooled so rapid typed
/// answers never wait on a decode.
enum Sfx {
  tap('tap.wav'),
  correct('correct.wav'),
  correctShort('correct_short.wav'),
  wrong('wrong.wav'),
  streak('streak.wav'),
  tick('tick.wav'),
  timerEnd('timer_end.wav'),
  countdown('countdown.wav'),
  go('go.wav'),
  buzz('buzz.wav'),
  reveal('reveal.wav'),
  hint('hint.wav'),
  coin('coin.wav'),
  eliminated('eliminated.wav'),
  notify('notify.wav'),
  badge('badge.m4a'),
  podium('podium.m4a'),
  promote('promote.m4a'),
  bingo('bingo.m4a');

  const Sfx(this.file);

  final String file;

  bool get pooled => file.endsWith('.wav');
}

class SfxService {
  SfxService({required this.enabled});

  final bool Function() enabled;
  final Map<Sfx, AudioPool> _pools = {};

  /// Plays the fanfares, which run for seconds. Nobody reads their position, and a player's
  /// default updater would ask the platform for it on every frame until the sound ends.
  final AudioPlayer _long = AudioPlayer()..positionUpdater = null;
  bool _warmed = false;

  Future<void> warmUp() async {
    if (_warmed) return;
    _warmed = true;
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient, options: const {}),
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      for (final s in Sfx.values.where((s) => s.pooled)) {
        _pools[s] = await AudioPool.create(source: AssetSource('sfx/${s.file}'), maxPlayers: 4);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('sfx warm-up failed: $e');
    }
  }

  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async {
    if (!enabled()) return;
    try {
      final pool = _pools[sfx];
      if (pool != null) {
        await pool.start(volume: volume);
      } else {
        await _long.stop();
        await _long.setPlaybackRate(rate);
        await _long.play(AssetSource('sfx/${sfx.file}'), volume: volume);
      }
    } catch (_) {
      // Sound is decoration; never let it surface.
    }
  }

  void dispose() {
    for (final p in _pools.values) {
      p.dispose();
    }
    _long.dispose();
  }
}

@Riverpod(keepAlive: true)
SfxService sfxService(Ref ref) {
  final s = SfxService(enabled: () => ref.read(soundEnabledProvider));
  ref.onDispose(s.dispose);
  return s;
}

@Riverpod(keepAlive: true)
class SoundEnabled extends _$SoundEnabled {
  @override
  bool build() => ref.watch(prefsProvider).sound;

  Future<void> set(bool v) async {
    state = v;
    await ref.read(prefsProvider).setSound(v);
  }
}
