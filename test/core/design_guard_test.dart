import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/shared/widgets/lamma_emoji.dart';

/// Source-level guards for the design rules a compiler cannot see: one icon set, and emoji
/// drawn as art rather than text.
void main() {
  final sources = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where(
        (f) =>
            f.path.endsWith('.dart') &&
            !f.path.endsWith('.g.dart') &&
            !f.path.endsWith('.freezed.dart') &&
            !f.path.contains('/gen/'),
      )
      .toList();

  test('icons come from LammaIcons, never Material Icons', () {
    final material = RegExp(r'\bIcons\.[a-z]');
    final offenders = [
      for (final f in sources)
        if (material.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(offenders, isEmpty, reason: 'Use LammaIcons (lib/core/theme/lamma_icons.dart)');
  });

  test('panes are read through the theme, so they follow the look', () {
    final offenders = [
      for (final f in sources)
        if (!f.path.startsWith('lib/core/theme/') &&
            f.readAsStringSync().contains('LammaPanes.of('))
          f.path,
    ];
    expect(offenders, isEmpty, reason: 'Use context.pane(hue)');
  });

  test('play screens never ask for the drifting decoration', () {
    final offenders = [
      for (final f in sources)
        if ((f.path.startsWith('lib/features/play/') || f.path.startsWith('lib/features/match/')) &&
            !f.path.endsWith('results_screen.dart') &&
            f.readAsStringSync().contains('ambient: true'))
          f.path,
    ];
    expect(offenders, isEmpty, reason: 'Ambient particles cost frames on the 60 fps screens');
  });

  test('the icon package is reached only through LammaIcons', () {
    final offenders = [
      for (final f in sources)
        if (f.readAsStringSync().contains('package:phosphor_flutter')) f.path,
    ];
    expect(offenders, isEmpty, reason: 'Add a row to tool/icons/build_icons.py instead');
  });

  test('no Text widget is handed an emoji that has bundled art', () {
    // A string literal as the first argument of Text(...), on the same or the next line.
    final literal = RegExp('\\bText\\(\\s*(?:\'([^\'\\n]*)\'|"([^"\\n]*)")');
    final offenders = <String>[];
    for (final f in sources) {
      final source = f.readAsStringSync();
      for (final m in literal.allMatches(source)) {
        final text = m.group(1) ?? m.group(2) ?? '';
        if (EmojiText.hasArtIn(text)) {
          final line = '\n'.allMatches(source.substring(0, m.start)).length + 1;
          offenders.add('${f.path}:$line  $text');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Draw emoji with LammaEmoji, StatChip or EmojiText, not as text',
    );
  });
}
