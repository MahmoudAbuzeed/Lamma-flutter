import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/prompts/prompt_view.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';

import '../../helpers/pump_screen.dart';

/// A CLASSIC row at 360 pt: 62 pt extent, 6 pt gap, 1 pt border, 12 pt padding,
/// and the prompt column takes 3 of 6 flex parts.
const _rowHeight = 62.0 - 6 - 2;
const _promptWidth = (360.0 - 32 - 24 - 2) * 3 / 6;

const _prompts = {
  'audio': ItemPrompt(kind: PromptKind.audio, mediaId: 'a1', durationMs: 4000),
  'audio with text': ItemPrompt(kind: PromptKind.audio, text: 'Which singer is this?'),
  'image': ItemPrompt(kind: PromptKind.image, text: 'Which brand is this logo for?'),
  'tts': ItemPrompt(kind: PromptKind.tts, text: 'The host reads this one'),
  'emoji': ItemPrompt(kind: PromptKind.emoji, text: '🦁👑'),
  'long text': ItemPrompt(
    kind: PromptKind.text,
    text: 'The capital of the country with the longest coastline in Africa',
  ),
};

void main() {
  for (final locale in [en, arEG]) {
    for (final MapEntry(key: name, value: prompt) in _prompts.entries) {
      testWidgets('a dense $name prompt fits a list row (${locale.toLanguageTag()})', (
        tester,
      ) async {
        await pumpScreen(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: _promptWidth,
                  height: _rowHeight,
                  child: Center(child: PromptView(prompt: prompt, dense: true)),
                ),
              ),
            ),
          ),
          locale: locale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a full-size audio prompt shrinks its bar on a narrow screen', (tester) async {
    await pumpScreen(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 150,
          child: PromptView(prompt: ItemPrompt(kind: PromptKind.audio, durationMs: 3000)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
