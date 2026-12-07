import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';

/// The hot path. A plain controller listener calls [onText] on every
/// keystroke; a hit clears the field with a haptic, a mint flash and a sound.
/// Nothing above this widget rebuilds while typing. Focus is kept after a hit.
class TypedAnswerField extends ConsumerStatefulWidget {
  const TypedAnswerField({
    required this.onText,
    super.key,
    this.onSubmitMiss,
    this.onSend,
    this.onPending,
    this.hint,
    this.enabled = true,
    this.textDirection,
  });

  /// Returns the id of the item the text answered, or null.
  final String? Function(String text) onText;

  /// Explicit submit (minefield / sudden death): called with the text when
  /// Enter is pressed without a hit.
  final void Function(String text)? onSubmitMiss;

  /// An answer judged when it is sent (a choice question typed): the send key and a send
  /// button call it with the text when it is not a hit, and it returns the verdict, null
  /// when nothing was judged.
  final bool? Function(String text)? onSend;

  /// The text as it stands after every change (empty once cleared), so a time-up can
  /// take it as the answer. Called from the controller listener: nothing rebuilds.
  final ValueChanged<String>? onPending;
  final String? hint;
  final bool enabled;
  final TextDirection? textDirection;

  @override
  ConsumerState<TypedAnswerField> createState() => TypedAnswerFieldState();

  /// The send button of [onSend], for tests and the walk-through driver.
  static const sendKey = ValueKey('typed-send');
}

class TypedAnswerFieldState extends ConsumerState<TypedAnswerField>
    with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  // Starts finished (value 1): at value 0 the field would sit in its correct-answer flash.
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: Motion.base,
    value: 1,
  );
  final _shake = ShakeController();
  String _last = '';
  bool _clearing = false;

  /// iOS drops the keyboard while the app is away; a field that had it gets it back.
  late final AppLifecycleListener _lifecycle;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _hadFocus = _focus.hasFocus,
      onShow: () {
        if (!_hadFocus) return;
        _hadFocus = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !widget.enabled) return;
          // A node that still holds focus has lost its keyboard: focusing again opens it.
          _focus
            ..unfocus()
            ..requestFocus();
        });
      },
    );
    _ctrl.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onChanged() {
    if (_clearing) return;
    final text = _ctrl.text;
    if (text == _last) return;
    _last = text;
    widget.onPending?.call(text);
    if (text.trim().isEmpty) return;
    final hit = widget.onText(text);
    if (hit != null) _celebrate();
  }

  void _celebrate() {
    _clearing = true;
    _ctrl.clear();
    _last = '';
    _clearing = false;
    widget.onPending?.call('');
    ref.read(hapticsProvider).correct();
    ref.read(sfxServiceProvider).play(Sfx.correctShort);
    SparkleBurst.fromWidget(context);
    _flash.forward(from: 0);
    if (!_focus.hasFocus) _focus.requestFocus();
  }

  void _submitted(String text) {
    if (text.trim().isEmpty) return;
    final hit = widget.onText(text);
    if (hit != null) {
      _celebrate();
      return;
    }
    if (widget.onSend case final send?) {
      switch (send(text)) {
        case true:
          _celebrate();
          return;
        case false:
          _missed();
        case null:
      }
    } else if (widget.onSubmitMiss != null) {
      widget.onSubmitMiss!(text);
      _missed();
    }
    _focus.requestFocus();
  }

  void _missed() {
    ref.read(hapticsProvider).wrong();
    ref.read(sfxServiceProvider).play(Sfx.wrong);
    _shake.shake();
    _clearing = true;
    _ctrl.clear();
    _last = '';
    _clearing = false;
    widget.onPending?.call('');
  }

  void requestFocus() => _focus.requestFocus();

  @override
  void dispose() {
    _lifecycle.dispose();
    _ctrl.dispose();
    _focus.dispose();
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = LammaShape.squircle(LammaRadius.md);
    return RepaintBoundary(
      child: Shake(
        controller: _shake,
        child: Stack(
          children: [
            // The glow is painted once and only faded: an animated blur is repainted on
            // every frame of a right answer.
            Positioned.fill(
              child: FadeTransition(
                opacity: ReverseAnimation(_flash),
                child: RepaintBoundary(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shape,
                      shadows: [
                        BoxShadow(color: c.correct.withValues(alpha: 0.35), blurRadius: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _field(c),
          ],
        ),
      ),
    );
  }

  Widget _field(LammaColors c) => AnimatedBuilder(
    animation: _flash,
    builder: (context, child) {
      final t = 1 - _flash.value;
      final border = Color.lerp(c.saffronText, c.correct, t)!;
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: Color.lerp(c.surface, c.correctSoft, t * 0.8),
          shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: border, width: 2)),
        ),
        child: child,
      );
    },
    child: TextField(
      controller: _ctrl,
      focusNode: _focus,
      enabled: widget.enabled,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      textInputAction: widget.onSubmitMiss == null && widget.onSend == null
          ? TextInputAction.done
          : TextInputAction.send,
      keyboardType: TextInputType.text,
      textCapitalization: TextCapitalization.none,
      textDirection: widget.textDirection,
      onSubmitted: _submitted,
      style: LammaType.titleLg.copyWith(color: c.textPrimary),
      decoration: InputDecoration(
        hintText: widget.hint ?? '…',
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        prefixIcon: Icon(LammaIcons.keyboard, color: c.textMuted),
        suffixIcon: widget.onSend == null
            ? null
            : IconButton(
                key: TypedAnswerField.sendKey,
                tooltip: context.l10n.sendAnswer,
                icon: Icon(LammaIcons.send, color: c.saffronText),
                onPressed: widget.enabled ? () => _submitted(_ctrl.text) : null,
              ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    ),
  );
}
