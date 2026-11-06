import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Search box. The default constructor is a tappable stand-in that opens the
/// search screen; [SearchField.live] is the real field.
class SearchField extends StatelessWidget {
  const SearchField({required VoidCallback this.onTap, super.key, this.hint})
    : controller = null,
      onChanged = null,
      onSubmitted = null,
      autofocus = false;

  const SearchField.live({
    super.key,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.hint,
  }) : onTap = null;

  final VoidCallback? onTap;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = hint ?? context.l10n.searchHint;
    if (onTap != null) {
      return Semantics(
        button: true,
        label: text,
        excludeSemantics: true,
        child: Squishy(
          onTap: onTap,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
            decoration: ShapeDecoration(
              color: c.surface,
              shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: c.outline)),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: c.textMuted),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: Text(
                    text,
                    style: LammaType.bodyLg.copyWith(color: c.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final ctrl = controller;
    return TextField(
      controller: ctrl,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        hintText: text,
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: ctrl == null
            ? null
            : ValueListenableBuilder<TextEditingValue>(
                valueListenable: ctrl,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          ctrl.clear();
                          onChanged?.call('');
                        },
                      ),
              ),
      ),
    );
  }
}
