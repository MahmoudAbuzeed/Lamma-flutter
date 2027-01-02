import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/theme.dart';

/// Themed text field with a label above the box.
class LammaTextField extends StatelessWidget {
  const LammaTextField({
    required this.label,
    super.key,
    this.controller,
    this.hint,
    this.helper,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.onEditingComplete,
    this.validator,
    this.autofocus = false,
    this.textDirection,
    this.prefix,
    this.suffix,
    this.maxLength,
    this.showCounter = false,
    this.inputFormatters,
    this.enabled = true,
    this.focusNode,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;

  /// A standing note under the box (a rule to meet); an error replaces it.
  final String? helper;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  /// In place of what the field does on its own when it is sent, which closes the keyboard.
  final VoidCallback? onEditingComplete;
  final FormFieldValidator<String>? validator;
  final bool autofocus;
  final TextDirection? textDirection;
  final Widget? prefix;
  final Widget? suffix;
  final int? maxLength;

  /// Shows "n/[maxLength]" under the box, for a limit the player would otherwise hit unaware.
  final bool showCounter;
  final List<TextInputFormatter>? inputFormatters;
  final bool enabled;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onFieldSubmitted: onSubmitted,
          onEditingComplete: onEditingComplete,
          validator: validator,
          autofocus: autofocus,
          textDirection: textDirection,
          maxLength: maxLength,
          inputFormatters: inputFormatters,
          enabled: enabled,
          style: LammaType.bodyLg.copyWith(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            prefixIcon: prefix,
            suffixIcon: suffix,
            counterText: showCounter ? null : '',
          ),
        ),
      ],
    );
  }
}
