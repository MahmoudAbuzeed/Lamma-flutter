import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/lamma_colors.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/core/theme/lamma_panes.dart';

/// WCAG 2.x contrast ratio; a translucent [fg] is composited onto [bg] first.
double _ratio(Color fg, Color bg) {
  final a = Color.alphaBlend(fg, bg).computeLuminance();
  final b = bg.computeLuminance();
  return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

void main() {
  test('text on every glass pane reaches 4.5:1 at both ends of its gradient', () {
    for (final look in LammaLook.values) {
      for (final hue in PaneHue.values) {
        final pane = LammaPanes.of(hue, look);
        final at = '${look.name} ${hue.name}';
        expect(_ratio(pane.on, pane.top), greaterThanOrEqualTo(4.5), reason: '$at top');
        expect(_ratio(pane.on, pane.bottom), greaterThanOrEqualTo(4.5), reason: '$at bottom');
        expect(_ratio(pane.onMuted, pane.top), greaterThanOrEqualTo(3), reason: '$at muted');
      }
    }
  });

  final sets = [
    for (final look in LammaLook.values)
      for (final b in Brightness.values) ('${look.name} ${b.name}', LammaColors.of(look, b)),
  ];

  test('the accent button label reaches 4.5:1 on amber', () {
    for (final (_, c) in sets) {
      expect(_ratio(LammaPanes.ink, c.coin), greaterThanOrEqualTo(4.5));
    }
  });

  test('wrong never looks like the brand colour', () {
    for (final (name, c) in sets) {
      final a = HSVColor.fromColor(c.wrong).hue;
      final b = HSVColor.fromColor(c.saffron).hue;
      final apart = (a - b).abs() > 180 ? 360 - (a - b).abs() : (a - b).abs();
      expect(apart, greaterThanOrEqualTo(40), reason: name);
    }
  });

  for (final (name, c) in sets) {
    group('$name theme', () {
      final backgrounds = {
        'canvas': c.canvas,
        'surface': c.surface,
        'surfaceRaised': Color.alphaBlend(c.surfaceRaised, c.surface),
      };

      test('text tokens reach 4.5:1 on every background', () {
        final text = {
          'textPrimary': c.textPrimary,
          'textSecondary': c.textSecondary,
          'textMuted': c.textMuted,
          'saffronText': c.saffronText,
          'coinText': c.coinText,
          'flameText': c.flameText,
          'correct': c.correct,
          'wrong': c.wrong,
          'xp': c.xp,
        };
        for (final MapEntry(key: fgName, value: fg) in text.entries) {
          for (final MapEntry(key: bgName, value: bg) in backgrounds.entries) {
            expect(_ratio(fg, bg), greaterThanOrEqualTo(4.5), reason: '$fgName on $bgName');
          }
        }
      });

      test('text on an answered row stays readable', () {
        for (final soft in [c.correctSoft, c.wrongSoft]) {
          final row = Color.alphaBlend(soft, c.surface);
          expect(_ratio(c.textPrimary, row), greaterThanOrEqualTo(7));
          expect(_ratio(c.textSecondary, row), greaterThanOrEqualTo(4.5));
        }
      });

      test('on-colors reach 4.5:1 on their fills', () {
        expect(_ratio(c.onSaffron, c.saffron), greaterThanOrEqualTo(4.5));
        expect(_ratio(c.onCorrect, c.correct), greaterThanOrEqualTo(4.5));
        expect(_ratio(c.onWrong, c.wrong), greaterThanOrEqualTo(4.5));
        expect(_ratio(c.onCoral, c.coral), greaterThanOrEqualTo(4.5));
        expect(_ratio(c.onLilac, c.lilac), greaterThanOrEqualTo(4.5));
      });

      test('control borders reach 3:1 (WCAG 1.4.11)', () {
        for (final MapEntry(key: bgName, value: bg) in backgrounds.entries) {
          expect(
            _ratio(c.outlineStrong, bg),
            greaterThanOrEqualTo(3),
            reason: 'outlineStrong on $bgName',
          );
        }
      });

      test('card edges stay visible against the canvas', () {
        expect(_ratio(c.outline, c.surface), greaterThanOrEqualTo(1.3));
        expect(_ratio(c.outline, c.canvas), greaterThanOrEqualTo(1.3));
      });
    });
  }
}
