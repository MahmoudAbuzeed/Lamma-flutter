import 'package:flutter/material.dart';

import '../../../../core/auth/auth_repository.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';

/// A country's flag as the system draws it. The emoji art set has no flags, so this
/// is the one place a flag is plain text; the name always stands beside it.
class CountryFlag extends StatelessWidget {
  const CountryFlag(this.code, {super.key, this.size = 20});

  final String code;
  final double size;

  static String emojiOf(String code) {
    final upper = code.toUpperCase();
    if (upper.length != 2) return '';
    const base = 0x1F1E6 - 0x41;
    return String.fromCharCodes([base + upper.codeUnitAt(0), base + upper.codeUnitAt(1)]);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      emojiOf(code),
      style: TextStyle(fontSize: size, height: 1.15),
      textScaler: TextScaler.noScaling,
    ),
  );
}

/// The country part of the phone box: flag, dial code and a caret. Opens the picker.
class CountryCodeButton extends StatelessWidget {
  const CountryCodeButton({
    required this.country,
    required this.countries,
    required this.onChanged,
    super.key,
    this.region,
    this.enabled = true,
  });

  final PhoneCountry country;
  final List<PhoneCountry> countries;
  final ValueChanged<PhoneCountry> onChanged;

  /// The device's region, pinned at the top of the list.
  final String? region;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final picked = await showCountryPicker(
      context,
      countries: countries,
      selected: country,
      region: region,
    );
    if (picked != null && picked.code != country.code) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: enabled,
      label: context.l10n.countryCodeLabel(country.name, country.dialCode),
      excludeSemantics: true,
      child: Squishy(
        enabled: enabled,
        onTap: () => _pick(context),
        pressedScale: 0.94,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: LammaSpace.md, end: LammaSpace.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CountryFlag(country.code),
              const SizedBox(width: LammaSpace.xs + 2),
              Text(country.dialCode, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
              const SizedBox(width: 2),
              Icon(LammaIcons.chevronDown, size: LammaIconSize.sm, color: c.textSecondary),
              const SizedBox(width: LammaSpace.sm),
              Container(width: 1, height: 24, color: c.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks a country from [countries]. Answers the pick, or null when the sheet is closed.
Future<PhoneCountry?> showCountryPicker(
  BuildContext context, {
  required List<PhoneCountry> countries,
  required PhoneCountry selected,
  String? region,
}) => showModalBottomSheet<PhoneCountry>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => CountryPickerSheet(countries: countries, selected: selected, region: region),
);

/// Folds the letters people type interchangeably in Arabic (أ إ آ → ا, ة → ه, ى → ي)
/// and the case of Latin ones, so a search finds a name however it was typed.
String _fold(String s) =>
    toAsciiDigits(s)
        .toLowerCase()
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .trim();

/// Whether [country] answers a search for [query]: part of its name, its ISO code, or the
/// start of its dial code (with or without the `+`, in either kind of digits).
bool countryMatches(PhoneCountry country, String query) {
  final q = _fold(query);
  if (q.isEmpty) return true;
  final digits = q.replaceAll(RegExp('[^0-9]'), '');
  if (digits.isNotEmpty && digits.length == q.replaceAll(RegExp(r'[\s+]'), '').length) {
    return country.dialCode.substring(1).startsWith(digits);
  }
  return _fold(country.name).contains(q) || country.code.toLowerCase() == q;
}

class CountryPickerSheet extends StatefulWidget {
  const CountryPickerSheet({
    required this.countries,
    required this.selected,
    super.key,
    this.region,
  });

  final List<PhoneCountry> countries;
  final PhoneCountry selected;
  final String? region;

  @override
  State<CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<CountryPickerSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The pick so far and the device's region, above the full list while nothing is typed.
  List<PhoneCountry> get _pinned {
    final region = widget.region?.toUpperCase();
    return [
      widget.selected,
      for (final c in widget.countries)
        if (c.code == region && c.code != widget.selected.code) c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final query = _query.text;
    final matches = [
      for (final country in widget.countries)
        if (countryMatches(country, query)) country,
    ];
    final pinned = query.trim().isEmpty ? _pinned : const <PhoneCountry>[];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
              child: Text(
                l10n.countryPickerTitle,
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: LammaSpace.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
              child: SearchField.live(
                controller: _query,
                hint: l10n.countrySearchHint,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: LammaSpace.sm),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        l10n.countryNoMatch,
                        style: LammaType.bodyLg.copyWith(color: c.textMuted),
                      ),
                    )
                  : SafeArea(
                      top: false,
                      child: ListView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
                          for (final country in pinned) _row(country),
                          if (pinned.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: LammaSpace.xl,
                                vertical: LammaSpace.xs,
                              ),
                              child: Container(height: 1, color: c.hairline),
                            ),
                          for (final country in matches) _row(country),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(PhoneCountry country) {
    final c = context.colors;
    final selected = country.code == widget.selected.code;
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(country),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl, vertical: LammaSpace.md),
          child: Row(
            children: [
              CountryFlag(country.code, size: 24),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Text(
                  country.name,
                  style: LammaType.bodyLg.copyWith(
                    color: c.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : null,
                  ),
                ),
              ),
              Text(
                country.dialCode,
                textDirection: TextDirection.ltr,
                style: LammaType.labelLg.copyWith(color: c.textSecondary),
              ),
              SizedBox(
                width: LammaIconSize.md + LammaSpace.sm,
                child: selected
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
