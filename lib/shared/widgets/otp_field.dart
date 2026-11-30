import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';
import 'ascii_digits_formatter.dart';

/// Six cells fed by one invisible field; auto-submits when full.
class OtpField extends StatefulWidget {
  const OtpField({required this.onCompleted, super.key, this.length = 6, this.shake});

  final ValueChanged<String> onCompleted;
  final int length;
  final ShakeController? shake;

  @override
  State<OtpField> createState() => OtpFieldState();
}

class OtpFieldState extends State<OtpField> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  void clear() {
    _ctrl.clear();
    setState(() {});
  }

  /// Fills the cells from a code copied out of the mail (Arabic digits and a
  /// spaced-out code included); false when the clipboard holds no code.
  Future<bool> pasteFromClipboard() async {
    final copied = toAsciiDigits((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '');
    final run = RegExp('\\d{${widget.length}}');
    final code =
        run.firstMatch(copied)?.group(0) ??
        run.matchAsPrefix(copied.replaceAll(RegExp(r'[\s-]'), ''))?.group(0);
    if (code == null || !mounted) return false;
    _ctrl.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    return true;
  }

  @override
  void initState() {
    super.initState();
    var last = '';
    _ctrl.addListener(() {
      // The controller also notifies for cursor moves; only a new code is sent.
      if (_ctrl.text == last) return;
      last = _ctrl.text;
      setState(() {});
      if (last.length == widget.length) widget.onCompleted(last);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = _ctrl.text;
    final cells = Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Cells narrow to share a tight width (a card, a small phone), never past 46.
          for (var i = 0; i < widget.length; i++)
            Flexible(
              child: StaggerIn(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: AnimatedContainer(
                    duration: Motion.fast,
                    constraints: const BoxConstraints(maxWidth: 46),
                    height: 56,
                    decoration: ShapeDecoration(
                      color: c.surface,
                      shape: LammaShape.squircle(
                        LammaRadius.md,
                        side: BorderSide(
                          color: i == text.length
                              ? c.saffronText
                              : (i < text.length ? c.outlineStrong : c.outline),
                          width: i == text.length ? 2 : 1,
                        ),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      i < text.length ? text[i] : '',
                      style: LammaType.displayMd.copyWith(color: c.textPrimary),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return GestureDetector(
      onTap: _focus.requestFocus,
      child: Stack(
        children: [
          widget.shake == null ? cells : Shake(controller: widget.shake!, child: cells),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  const AsciiDigitsFormatter(),
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                autofillHints: const [AutofillHints.oneTimeCode],
                showCursor: false,
                enableInteractiveSelection: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
