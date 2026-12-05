import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';

/// Each language under its own name, so a player who cannot read the one on screen still
/// finds theirs.
String languageName(L10n l10n, AppLocale locale) => switch (locale) {
  AppLocale.arEG => l10n.languageArEg,
  AppLocale.ar => l10n.languageAr,
  AppLocale.en => l10n.languageEn,
};

/// The intro's language switch: the language on screen, which opens the choice of all three.
class LanguagePill extends StatelessWidget {
  const LanguagePill({required this.locale, required this.onChanged, super.key});

  final AppLocale locale;
  final ValueChanged<AppLocale> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await showLanguagePicker(context, selected: locale);
    if (picked != null && picked != locale) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final name = languageName(l10n, locale);
    return Semantics(
      button: true,
      label: '${l10n.language}: $name',
      excludeSemantics: true,
      child: Squishy(
        onTap: () => _pick(context),
        pressedScale: 0.94,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            widthFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: c.surface.withValues(alpha: 0.72),
                shape: StadiumBorder(side: BorderSide(color: c.outline)),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  LammaSpace.md,
                  LammaSpace.xs + 2,
                  LammaSpace.sm,
                  LammaSpace.xs + 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LammaIcons.translate, size: LammaIconSize.sm, color: c.textSecondary),
                    const SizedBox(width: LammaSpace.xs + 2),
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LammaType.labelLg.copyWith(color: c.textPrimary),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(LammaIcons.chevronDown, size: LammaIconSize.sm, color: c.textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The three languages. Answers the pick, or null when the sheet is closed.
Future<AppLocale?> showLanguagePicker(BuildContext context, {required AppLocale selected}) =>
    showModalBottomSheet<AppLocale>(
      context: context,
      useRootNavigator: true,
      builder: (_) => LanguagePickerSheet(selected: selected),
    );

class LanguagePickerSheet extends StatelessWidget {
  const LanguagePickerSheet({required this.selected, super.key});

  final AppLocale selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: LammaSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
              child: Text(
                l10n.language,
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: LammaSpace.sm),
            for (final option in AppLocale.values) _row(context, option),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, AppLocale option) {
    final c = context.colors;
    final isSelected = option == selected;
    return Semantics(
      selected: isSelected,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(option),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl, vertical: LammaSpace.md),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  languageName(context.l10n, option),
                  style: LammaType.bodyLg.copyWith(
                    color: c.textPrimary,
                    fontWeight: isSelected ? FontWeight.w700 : null,
                  ),
                ),
              ),
              SizedBox(
                width: LammaIconSize.md + LammaSpace.sm,
                child: isSelected
                    ? Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Icon(LammaIcons.check, size: LammaIconSize.md, color: c.saffronText),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
