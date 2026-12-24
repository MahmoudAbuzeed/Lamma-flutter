import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/stickers/domain/sticker_files.dart';
import 'package:lamma/features/stickers/domain/sticker_pack.dart';

Uint8List _asset(String name) => File('assets/stickers/$name').readAsBytesSync();
Uint8List _fixture(String name) => File('test/fixtures/stickers/$name').readAsBytesSync();

Matcher _refused(StickerProblem problem) =>
    throwsA(isA<StickerRefused>().having((e) => e.problem, 'problem', problem));

/// Where each page of an Ogg file starts.
List<int> _pages(Uint8List b) {
  final at = <int>[];
  for (var i = 0; i < b.length;) {
    at.add(i);
    final segments = b[i + 26];
    i += 27 + segments + b.sublist(i + 27, i + 27 + segments).fold(0, (a, s) => a + s);
  }
  return at;
}

void main() {
  group('the stickers that come with the app', () {
    test('are enough for a pack, and the first is the default', () {
      expect(builtInStickers.length, greaterThanOrEqualTo(StickerLimits.minPack));
      expect(builtInStickers.first.id, 'invite_1');
    });

    for (final sticker in builtInStickers) {
      test('${sticker.id} is a moving picture WhatsApp takes, with its sound once', () async {
        final picture = _asset(sticker.image);
        expect(stickerForPack(picture), same(picture), reason: 'it already moves');
        final codec = await ui.instantiateImageCodec(picture);
        expect(codec.frameCount, greaterThan(1));
        var ms = 0;
        for (var i = 0; i < codec.frameCount; i++) {
          final frame = await codec.getNextFrame();
          expect((frame.image.width, frame.image.height), (512, 512));
          ms += frame.duration.inMilliseconds;
        }
        expect(sticker.sound, isNotNull);
        final sound = _asset(sticker.sound!);
        expect(soundForPack(sound).extension, 'opus');
        // Not twice over: the sound is as long as the picture it goes with.
        final pages = _pages(sound);
        final samples = ByteData.sublistView(sound).getUint32(pages.last + 6, Endian.little);
        expect(samples / 48, closeTo(ms, 120));
        // The same sound for playing inside the app.
        expect(soundForPack(_asset('${sticker.id}.m4a')).extension, 'm4a');
        expect(sticker.emojis.length, inInclusiveRange(1, 3));
        expect(sticker.label.length, inInclusiveRange(1, 255));
      });
    }

    test('the pack icon is a small PNG', () async {
      final icon = _asset(StickerPack.trayFile);
      expect(icon.length, lessThanOrEqualTo(50 * 1000));
      expect(icon.sublist(1, 4), 'PNG'.codeUnits);
      final frame = await (await ui.instantiateImageCodec(icon)).getNextFrame();
      expect((frame.image.width, frame.image.height), (96, 96));
    });
  });

  group('a picked sticker', () {
    for (final name in ['still.webp', 'alpha.webp', 'lossless.webp']) {
      test('$name does not move, so it goes in as two equal frames', () async {
        final still = _fixture(name);
        final out = stickerForPack(still);
        final codec = await ui.instantiateImageCodec(out);
        expect(codec.frameCount, 2);
        final before = await (await ui.instantiateImageCodec(still)).getNextFrame();
        final pixels = (await before.image.toByteData())!.buffer.asUint8List();
        for (var i = 0; i < 2; i++) {
          final frame = await codec.getNextFrame();
          expect(frame.duration.inMilliseconds, 500);
          expect((await frame.image.toByteData())!.buffer.asUint8List(), pixels);
        }
        expect(stickerForPack(out), same(out), reason: 'picked again, it is left alone');
      });
    }

    test('of another size or another kind is refused', () {
      expect(() => stickerForPack(_fixture('small.webp')), _refused(StickerProblem.notASticker));
      expect(() => stickerForPack(_asset('tray.png')), _refused(StickerProblem.notASticker));
      expect(() => stickerForPack(Uint8List(0)), _refused(StickerProblem.notASticker));
    });

    test('over 500 KB or 10 seconds is refused', () {
      final moving = _asset('invite_1.webp');
      final heavy = BytesBuilder()
        ..add(moving)
        ..add('JUNK'.codeUnits)
        ..add([0, 0, 2, 0]) // 131072 bytes
        ..add(Uint8List(131072));
      expect(() => stickerForPack(heavy.takeBytes()), _refused(StickerProblem.tooBig));

      final slow = Uint8List.fromList(moving);
      final frame = String.fromCharCodes(slow).indexOf('ANMF') + 8;
      slow.setAll(frame + 12, [0x10, 0x27, 0]); // one frame of 10 seconds, and the others
      expect(() => stickerForPack(slow), _refused(StickerProblem.tooBig));
    });

    test('cut off anywhere is refused, never a crash', () {
      final moving = _asset('invite_1.webp');
      for (final file in [_fixture('still.webp'), _fixture('alpha.webp'), moving]) {
        for (var cut = 0; cut < 400; cut++) {
          expect(
            () => stickerForPack(Uint8List.sublistView(file, 0, cut)),
            _refused(StickerProblem.notASticker),
            reason: 'cut at $cut',
          );
        }
      }
    });
  });

  group('a picked sound', () {
    test('loses the edit list WhatsApp refuses, and nothing else moves', () {
      final raw = _fixture('edit.m4a');
      expect(String.fromCharCodes(raw), contains('edts'));
      final out = soundForPack(raw);
      expect(out.extension, 'm4a');
      expect(String.fromCharCodes(out.bytes), isNot(contains('edts')));
      expect(out.bytes.length, raw.length);
      final changed = [
        for (var i = 0; i < raw.length; i++)
          if (raw[i] != out.bytes[i]) i,
      ];
      expect(changed.length, inInclusiveRange(1, 4));
      expect(String.fromCharCodes(raw), contains('edts'), reason: 'the picked bytes are kept');
    });

    test('with a gap in its timestamps is refused: WhatsApp on iPhone rejects the pack', () {
      final sound = _asset('invite_3.opus');
      final pages = _pages(sound);
      expect(pages.length, greaterThan(4));
      final gap = Uint8List.fromList(sound);
      final data = ByteData.sublistView(gap);
      for (final page in pages.skip(4)) {
        data.setUint32(page + 6, data.getUint32(page + 6, Endian.little) + 960, Endian.little);
      }
      expect(() => soundForPack(gap), _refused(StickerProblem.badSound));
    });

    test('that is no sound, too long or too big is refused', () {
      expect(() => soundForPack(_asset('tray.png')), _refused(StickerProblem.badSound));
      expect(() => soundForPack(Uint8List(300 * 1000)), _refused(StickerProblem.badSound));
      final long = Uint8List.fromList(_fixture('edit.m4a'));
      final mvhd = String.fromCharCodes(long).indexOf('mvhd') + 4;
      final data = ByteData.sublistView(long);
      data.setUint32(mvhd + 16, data.getUint32(mvhd + 12) * 11);
      expect(() => soundForPack(long), _refused(StickerProblem.badSound));
    });

    test('cut off anywhere is refused, never a crash', () {
      for (final file in [_fixture('edit.m4a'), _asset('invite_1.opus')]) {
        for (var cut = 0; cut < 1500; cut += 3) {
          try {
            soundForPack(Uint8List.sublistView(file, 0, cut));
          } on StickerRefused {
            // Expected; anything else fails the test.
          }
        }
      }
    });
  });
}
