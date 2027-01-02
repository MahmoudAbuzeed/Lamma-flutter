import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/providers/core_providers.dart';
import '../../core/theme/lamma_look.dart';

part 'sfx_service.g.dart';

/// Named UI sounds in `assets/sfx/`. Short hits are pooled so rapid typed
/// answers never wait on a decode.
enum Sfx {
  tap('tap.wav', blossom: 'tap_blossom.wav'),
  correct('correct.wav', blossom: 'correct_blossom.wav'),
  correctShort('correct_short.wav', blossom: 'correct_short_blossom.wav'),
  wrong('wrong.wav', blossom: 'wrong_blossom.wav'),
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

  /// Thrown in a room by one player at another.
  splat('splat.wav'),
  heart('heart.wav'),
  laugh('laugh.wav'),
  zaghrouta('zaghrouta.wav'),

  /// Someone else in the room came on the voice or video call.
  callJoin('call_join.wav'),
  badge('badge.m4a'),
  podium('podium.m4a'),
  promote('promote.m4a'),
  bingo('bingo.m4a');

  const Sfx(this.file, {this.blossom});

  final String file;

  /// The Blossom look's version of the cue, when it has one.
  final String? blossom;

  bool get pooled => file.endsWith('.wav');

  String fileFor(LammaLook look) => look == LammaLook.blossom ? blossom ?? file : file;
}

class SfxService {
  SfxService({
    required this.enabled,
    LammaLook Function()? look,
    @visibleForTesting Future<AudioPool> Function(String file)? pool,
    @visibleForTesting DateTime Function()? now,
  }) : look = look ?? (() => LammaLook.classic),
       _pool = pool ?? _poolOf,
       _now = now ?? DateTime.now;

  /// Android gives an app 40 audio tracks. A player keeps its track once it has played, and the
  /// plugin closes the app when it cannot get one. So each sound keeps one player ([_kept]), more
  /// are made only while it overlaps itself, and no more than [burst] sounds start in [_window],
  /// which is longer than any of them.
  static const maxTracks = 40;
  static const _kept = 1;
  static const burst = 10;
  static const _window = Duration(seconds: 2);

  static Future<AudioPool> _poolOf(String file) =>
      AudioPool.create(source: AssetSource('sfx/$file'), maxPlayers: _kept);

  /// The files that have a pool.
  static Set<String> get pooledFiles => {
    for (final s in Sfx.values.where((s) => s.pooled)) ...[s.file, ?s.blossom],
  };

  /// What else can hold a track: a fanfare, a question's clip, a spoken line, a sticker, a call.
  static const _others = 5;

  /// The most tracks the app can hold at once.
  @visibleForTesting
  static int get mostTracks => pooledFiles.length * _kept + burst + _others;

  final Future<AudioPool> Function(String file) _pool;
  final DateTime Function() _now;
  final List<DateTime> _started = [];

  final bool Function() enabled;
  final LammaLook Function() look;

  /// Keyed by file, so a cue's Blossom version has its own pool.
  final Map<String, AudioPool> _pools = {};

  /// Plays the fanfares, which run for seconds. Nobody reads their position, and a player's
  /// default updater would ask the platform for it on every frame until the sound ends.
  final AudioPlayer _long = AudioPlayer()..positionUpdater = null;
  bool _warmed = false;

  /// Sounds are decoration: they follow the silent switch and play over the
  /// player's own music.
  static final AudioContext _context = AudioContext(
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient, options: const {}),
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  Future<void> warmUp() async {
    if (_warmed) return;
    _warmed = true;
    try {
      await AudioPlayer.global.setAudioContext(_context);
      for (final f in pooledFiles) {
        _pools[f] = await _pool(f);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('sfx warm-up failed: $e');
    }
  }

  /// Takes the audio session back after a call. A call switches the session
  /// to play-and-record for the microphone and leaves it there when it ends.
  Future<void> reclaimSession() async {
    if (!_warmed) return;
    try {
      await AudioPlayer.global.setAudioContext(_context);
    } catch (_) {
      // Sound is decoration; never let it surface.
    }
  }

  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async {
    if (!enabled()) return;
    try {
      final file = sfx.fileFor(look());
      final pool = _pools[file];
      if (pool != null) {
        final now = _now();
        _started.removeWhere((at) => now.difference(at) >= _window);
        if (_started.length >= burst) return;
        _started.add(now);
        await pool.start(volume: volume);
      } else {
        await _long.stop();
        await _long.setPlaybackRate(rate);
        await _long.play(AssetSource('sfx/$file'), volume: volume);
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
  final s = SfxService(
    enabled: () => ref.read(soundEnabledProvider),
    look: () => ref.read(themeLookControllerProvider),
  );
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
