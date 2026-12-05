import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/error_codes.dart';
import '../../../../core/theme/theme.dart';

/// "Resend code" behind a countdown, with a line under it about slow or filtered mail.
///
/// The countdown is as long as the server's window for codes ([wait]), so the button is
/// never offered while the server would refuse it; a refusal restarts it anyway, from the
/// seconds the server names when it names them.
class ResendCodeButton extends StatefulWidget {
  const ResendCodeButton({required this.onResend, super.key, this.wait = defaultWait, this.hint});

  /// Asks the server for a new code; throws what the server answered.
  final Future<void> Function() onResend;

  /// Before the first resend.
  final Duration wait;

  /// The line under the button; a mailed code's spam-folder hint when null.
  final String? hint;

  static const defaultWait = Duration(seconds: 60);

  @override
  State<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends State<ResendCodeButton> {
  late int _left = widget.wait.inSeconds;
  bool _busy = false;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _restart(widget.wait.inSeconds);
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }

  void _restart([int? seconds]) {
    _countdown?.cancel();
    _left = seconds ?? ResendCodeButton.defaultWait.inSeconds;
    if (_left <= 0) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_left <= 1) timer.cancel();
      setState(() => _left--);
    });
  }

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await widget.onResend();
      if (!mounted) return;
      showToast(context, context.l10n.otpResent);
      setState(_restart);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      if (e case ApiHttpError(:final envelope) when envelope.code == ErrorCodes.phoneCodeCooldown) {
        setState(() => _restart((envelope.params?['seconds'] as num?)?.toInt()));
      } else if (e case ApiHttpError(:final envelope)
          when envelope.code == ErrorCodes.rateLimited) {
        setState(_restart);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final ready = _left == 0 && !_busy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: ready ? _resend : null,
          child: Text(
            _left == 0 ? l10n.otpResend : '${l10n.otpResend} ($_left)',
            style: LammaType.labelLg.copyWith(color: ready ? c.saffronText : c.textMuted),
          ),
        ),
        Text(
          widget.hint ?? l10n.otpSpamHint,
          textAlign: TextAlign.center,
          style: LammaType.bodySm.copyWith(color: c.textMuted),
        ),
      ],
    );
  }
}
