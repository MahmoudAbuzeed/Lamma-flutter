import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/sticker_pack.dart';

part 'sticker_voice.g.dart';

/// Plays a sticker's sound in the app, once, when the player taps it.
class StickerVoice {
  AudioPlayer? _player;

  Future<void> play(Sticker sticker, Directory folder) async {
    final sound = sticker.sound;
    if (sound == null) return;
    try {
      final player = _player ??= AudioPlayer()..positionUpdater = null;
      await player.stop();
      await player.play(
        // WhatsApp wants Opus, which older iPhones cannot play outside it: the app's own
        // stickers carry the same sound as an M4A for this.
        sticker.mine
            ? DeviceFileSource('${folder.path}/$sound')
            : AssetSource('stickers/${sticker.id}.m4a'),
      );
    } on Object {
      // The sound still plays in WhatsApp; hearing it here is a preview.
    }
  }

  Future<void> stop() async {
    try {
      await _player?.stop();
    } on Object {
      // Nothing was playing.
    }
  }

  void dispose() => _player?.dispose();
}

@riverpod
StickerVoice stickerVoice(Ref ref) {
  final voice = StickerVoice();
  ref.onDispose(voice.dispose);
  return voice;
}
