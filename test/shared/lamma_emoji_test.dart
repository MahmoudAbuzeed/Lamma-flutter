import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/motion/motion_scale.dart';
import 'package:lamma/shared/widgets/emoji_art_index.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

void main() {
  test('keys drop the variation selector and join code points', () {
    expect(LammaEmoji.keyOf('🔥'), '1f525');
    expect(LammaEmoji.keyOf('⚔️'), '2694');
    expect(LammaEmoji.keyOf('5️⃣'), '35-20e3');
    expect(LammaEmoji.hasArt('🪙'), isTrue);
    expect(LammaEmoji.hasArt('🇪🇬'), isFalse);
  });

  test('the index and the images on disk agree', () {
    final onDisk = {
      for (final f in Directory('assets/emoji').listSync().whereType<File>())
        if (f.path.endsWith('.png')) f.uri.pathSegments.last.replaceAll('.png', ''),
    };
    expect(onDisk, emojiArtKeys);
    final loops = {
      for (final f in Directory('assets/emoji/animated').listSync().whereType<File>())
        if (f.path.endsWith('.png')) f.uri.pathSegments.last.replaceAll('.png', ''),
    };
    expect(loops, emojiAnimatedKeys);
    expect(emojiArtKeys.containsAll(emojiAnimatedKeys), isTrue, reason: 'a loop needs its still');
  });

  test('every loop decodes as an animation', () async {
    for (final key in emojiAnimatedKeys) {
      final bytes = File('assets/emoji/animated/$key.png').readAsBytesSync();
      final codec = await ui.instantiateImageCodec(bytes);
      expect(codec.frameCount, greaterThan(1), reason: key);
      expect(codec.repetitionCount, -1, reason: '$key loops forever');
      codec.dispose();
    }
  });

  String assetOf(WidgetTester tester) =>
      (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName;

  testWidgets('the cat plays its loop when motion allows decoration', (tester) async {
    await pumpScreen(tester, const LammaEmoji('🐈', size: 32), motion: MotionScale.full);
    expect(assetOf(tester), 'assets/emoji/animated/1f408.png');
  });

  testWidgets('the cat holds still under reduced motion', (tester) async {
    await pumpScreen(tester, const LammaEmoji('🐈', size: 32), motion: MotionScale.reduced);
    expect(assetOf(tester), 'assets/emoji/1f408.png');
  });

  testWidgets('an emoji with art is an image; one without stays a glyph', (tester) async {
    await pumpScreen(
      tester,
      const Column(children: [LammaEmoji('🔥', size: 32), LammaEmoji('🇪🇬', size: 32)]),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(tester.getSize(find.byType(Image)), const Size(32, 32));
    expect(find.text('🇪🇬'), findsOneWidget);
    expect(find.text('🔥'), findsNothing);
  });

  testWidgets('EmojiText keeps the words and draws the emoji', (tester) async {
    await pumpScreen(tester, const EmojiText('⏱️ 60s/❓ go 🇪🇬'));
    final text = tester.widget<Text>(find.byType(Text).first);
    final plain = text.textSpan!.toPlainText(includePlaceholders: false);
    expect(plain, contains('60s/'));
    expect(plain, contains('go 🇪🇬'));
    expect(plain, isNot(contains('⏱')));
    expect(find.byType(Image), findsNWidgets(2));
    expect(EmojiText.hasArtIn('plain words ✓'), isFalse);
  });
}
