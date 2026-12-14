import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/auth/auth_repository.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import 'country_code_picker.dart';
import 'phone_code_words.dart';

/// The number box with its country, "Send code", and the lines the handoff asks for
/// beside it. A problem shows under the button: a toast would sit behind the keyboard.
class PhoneSignInForm extends ConsumerStatefulWidget {
  const PhoneSignInForm({
    required this.onSubmit,
    super.key,
    this.loading = false,
    this.enabled = true,
    this.error,
    this.onFocusChanged,
  });

  /// [phone] is what was typed, digits only; the server reads it in [country].
  final void Function(String phone, PhoneCountry country) onSubmit;
  final bool loading;
  final bool enabled;

  /// What the server said about the last try.
  final String? error;

  /// Whether the number box has the keyboard.
  final ValueChanged<bool>? onFocusChanged;

  @override
  ConsumerState<PhoneSignInForm> createState() => _PhoneSignInFormState();
}

class _PhoneSignInFormState extends ConsumerState<PhoneSignInForm> {
  final _number = TextEditingController();
  final _focus = FocusNode();

  /// The player's own pick; until then the country follows [PhoneCountries.initial].
  PhoneCountry? _picked;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => widget.onFocusChanged?.call(_focus.hasFocus));
    _number.addListener(() {
      if (_problem != null) setState(() => _problem = null);
    });
  }

  @override
  void dispose() {
    _number.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? get _region => WidgetsBinding.instance.platformDispatcher.locale.countryCode;

  PhoneCountry _countryIn(PhoneCountries list) =>
      list.byCode(_picked?.code) ??
      list.initial(last: ref.read(prefsProvider).lastPhoneCountry, region: _region);

  void _submit(PhoneCountry country) {
    final l10n = context.l10n;
    final digits = toAsciiDigits(_number.text).replaceAll(RegExp('[^0-9]'), '');
    final problem = digits.isEmpty
        ? l10n.errRequired
        : digits.length < 6
        ? l10n.phoneTooShort
        : null;
    setState(() => _problem = problem);
    if (problem != null) return;
    _focus.unfocus();
    widget.onSubmit(digits, country);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final list = ref.watch(phoneCountriesProvider).value ?? PhoneCountries.fallback;
    final country = _countryIn(list);
    final words = PhoneCodeWords(l10n, list.channel);
    final active = widget.enabled && !widget.loading;
    final error = _problem ?? widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.phoneNumber, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
        const SizedBox(height: 6),
        // A number reads left to right in every language, its country code first.
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _number,
            focusNode: _focus,
            enabled: active,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [
              const AsciiDigitsFormatter(),
              FilteringTextInputFormatter.allow(RegExp(r'[0-9 \-]')),
              LengthLimitingTextInputFormatter(20),
            ],
            onSubmitted: (_) => _submit(country),
            // The phone keypad has no key that closes it or sends.
            onTapOutside: (_) => _focus.unfocus(),
            // So the scroll that lifts the number above the keypad lifts the line about
            // the code and "Send code" with it.
            scrollPadding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              110 + MediaQuery.textScalerOf(context).scale(24),
            ),
            style: LammaType.bodyLg.copyWith(color: c.textPrimary),
            decoration: InputDecoration(
              prefixIcon: CountryCodeButton(
                country: country,
                countries: list.countries,
                region: _region,
                enabled: active,
                onChanged: (picked) => setState(() => _picked = picked),
              ),
              prefixIconConstraints: const BoxConstraints(minHeight: 48),
              // The words go under the button; the box only turns red.
              error: error == null ? null : const SizedBox.shrink(),
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.sm),
        Row(
          children: [
            Icon(words.icon, size: LammaIconSize.sm, color: c.textSecondary),
            const SizedBox(width: LammaSpace.xs + 2),
            Expanded(
              child: Text(
                words.willSend,
                style: LammaType.labelMd.copyWith(color: c.textSecondary),
              ),
            ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: LammaSpace.md),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: LammaType.bodyMd.copyWith(color: c.wrong),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: LammaSpace.lg),
        LammaButton(
          label: l10n.phoneSendCode,
          icon: const Icon(LammaIcons.send),
          loading: widget.loading,
          onPressed: active ? () => _submit(country) : null,
        ),
        const SizedBox(height: LammaSpace.sm),
        Text(
          l10n.phoneFinePrint,
          style: LammaType.labelSm.copyWith(color: c.textMuted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
