import 'dart:async';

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
              shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: c.hairline)),
              shadows: LammaGlow.paper(context),
            ),
            child: Row(
              children: [
                Icon(LammaIcons.search, size: LammaIconSize.md, color: c.textMuted),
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
        prefixIcon: const Icon(LammaIcons.search),
        suffixIcon: ctrl == null
            ? null
            : ValueListenableBuilder<TextEditingValue>(
                valueListenable: ctrl,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                        icon: const Icon(LammaIcons.close),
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

/// Search box that filters a list on the server. It waits for [minLength]
/// characters and a short pause before calling [onQuery] with the trimmed
/// text; clearing the box reports an empty query at once.
class ListSearchField extends StatefulWidget {
  const ListSearchField({
    required this.onQuery,
    super.key,
    this.hint,
    this.padding = const EdgeInsets.fromLTRB(
      LammaSpace.gutter,
      LammaSpace.sm,
      LammaSpace.gutter,
      LammaSpace.md,
    ),
    this.debounce = const Duration(milliseconds: 250),
    this.minLength = 2,
  });

  final ValueChanged<String> onQuery;
  final String? hint;
  final EdgeInsetsGeometry padding;
  final Duration debounce;
  final int minLength;

  @override
  State<ListSearchField> createState() => _ListSearchFieldState();
}

class _ListSearchFieldState extends State<ListSearchField> {
  final _ctrl = TextEditingController();
  Timer? _timer;
  String _sent = '';

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  String _effective(String text) {
    final q = text.trim();
    return q.length >= widget.minLength ? q : '';
  }

  void _changed(String text) {
    _timer?.cancel();
    final next = _effective(text);
    if (next == _sent) return;
    if (next.isEmpty) {
      _emit('');
    } else {
      _timer = Timer(widget.debounce, () => _emit(next));
    }
  }

  void _submitted(String text) {
    _timer?.cancel();
    final next = _effective(text);
    if (next != _sent) _emit(next);
  }

  void _emit(String q) {
    if (!mounted) return;
    _sent = q;
    widget.onQuery(q);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: widget.padding,
    child: SearchField.live(
      controller: _ctrl,
      hint: widget.hint,
      onChanged: _changed,
      onSubmitted: _submitted,
    ),
  );
}
