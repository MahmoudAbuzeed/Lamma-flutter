import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';

/// The signals an actor may use instead of words. A reminder, not a rule: the
/// server only takes the microphone.
Future<void> showAflamSignalsSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (ctx) {
    final l10n = ctx.l10n;
    final c = ctx.colors;
    final lines = [
      ('🎬', l10n.aflamSignalFilm),
      ('🎭', l10n.aflamSignalPlay),
      ('📺', l10n.aflamSignalSeries),
      ('🌍', l10n.aflamSignalOrigin),
      ('✋', l10n.aflamSignalWords),
      ('🔤', l10n.aflamSignalWhich),
      ('🙈', l10n.aflamSignalSilence),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.aflamSignalsTitle, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.md),
            for (final (emoji, text) in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: LammaSpace.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LammaEmoji(emoji, size: LammaIconSize.xl),
                    const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: Text(text, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  },
);
