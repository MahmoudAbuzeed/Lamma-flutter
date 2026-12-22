import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'room_code_input.dart';

/// The way into someone else's room: a field for its code or a pasted invite link. «Join»
/// stays quiet until the text is one of the two, then lights up as the thing to press.
class JoinCodeCard extends ConsumerStatefulWidget {
  const JoinCodeCard({super.key});

  static const Key joinKey = ValueKey('join-room');

  @override
  ConsumerState<JoinCodeCard> createState() => _JoinCodeCardState();
}

class _JoinCodeCardState extends ConsumerState<JoinCodeCard> with SingleTickerProviderStateMixin {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Motion.bouncy,
    value: 1,
  );
  late final Animation<double> _popped = Tween<double>(
    begin: 0.86,
    end: 1,
  ).animate(CurvedAnimation(parent: _pop, curve: Motion.overshoot));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _code.addListener(_onText);
  }

  void _onFocus() => setState(() {});

  void _onText() {
    final ready = roomJoinPath(_code.text) != null;
    if (ready == _ready) return;
    setState(() => _ready = ready);
    if (!ready) return;
    ref.read(hapticsProvider).light();
    if (context.motion.structure) _pop.forward(from: 0);
  }

  /// A room code, or a pasted invite link (which keeps its invite code).
  ///
  /// The field is emptied and let go on the way out: a code left in it would meet the
  /// player coming back from the room with a lit «Join» and the keyboard up again.
  void _join(String input) {
    final path = roomJoinPath(input);
    if (path == null) return;
    _focus.unfocus();
    _code.clear();
    context.push(path);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    _code.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final focused = _focus.hasFocus;
    return GlowCard(
      // One point less under the 2 pt focus ring, so the field does not shift.
      padding: EdgeInsets.all(focused ? LammaSpace.xs - 1 : LammaSpace.xs),
      borderSide: focused ? BorderSide(color: c.saffronText, width: 2) : null,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _code,
              focusNode: _focus,
              keyboardType: TextInputType.number,
              inputFormatters: const [AsciiDigitsFormatter(), RoomCodeFormatter()],
              textDirection: TextDirection.ltr,
              // Digits run left to right, but they start where the hint stood: beside the «#».
              textAlign: Directionality.of(context) == TextDirection.rtl
                  ? TextAlign.right
                  : TextAlign.left,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              // The card is the field's box and shows the focus ring.
              decoration: InputDecoration(
                hintText: l10n.roomCodeOrLink,
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: LammaSpace.sm),
                prefixIcon: Icon(LammaIcons.hash, size: LammaIconSize.md, color: c.textMuted),
                prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              ),
              onSubmitted: _join,
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          // Tall enough for the lit button's lip, so the card keeps its height when it lights.
          SizedBox(
            height: LammaButtonSize.md.height + 4,
            child: Center(
              child: ScaleTransition(
                scale: _popped,
                child: LammaButton(
                  key: JoinCodeCard.joinKey,
                  label: l10n.join,
                  kind: _ready ? LammaButtonKind.primary : LammaButtonKind.ghost,
                  size: LammaButtonSize.md,
                  expand: false,
                  onPressed: _ready ? () => _join(_code.text) : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
