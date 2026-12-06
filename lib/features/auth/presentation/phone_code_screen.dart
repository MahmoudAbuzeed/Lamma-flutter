import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_upgrade.dart';
import 'widgets/auth_stage.dart';
import 'widgets/resend_code_button.dart';

/// Where the code for [phone] (E.164) is typed; [wait] is the server's seconds until a
/// resend, [channel] where the code went.
String phoneCodeLocation(
  BuildContext context, {
  required String phone,
  required int wait,
  String channel = PhoneCodeScreen.whatsapp,
}) => keepAuthUpgrade(
  context,
  Uri(
    path: Routes.phoneCode,
    queryParameters: {
      'phone': phone,
      'wait': '$wait',
      if (channel != PhoneCodeScreen.whatsapp) 'channel': channel,
    },
  ).toString(),
);

/// The second step of phone sign-in: the code that came on WhatsApp. A new number becomes
/// an account here, and one still on a made-up name is asked for a name first.
class PhoneCodeScreen extends ConsumerStatefulWidget {
  const PhoneCodeScreen({required this.phone, super.key, this.wait = 60, this.channel = whatsapp});

  static const whatsapp = 'whatsapp';

  final String phone;
  final int wait;
  final String channel;

  @override
  ConsumerState<PhoneCodeScreen> createState() => _PhoneCodeScreenState();
}

class _PhoneCodeScreenState extends ConsumerState<PhoneCodeScreen>
    with AuthStageReactions<PhoneCodeScreen> {
  final _otp = GlobalKey<OtpFieldState>();
  final _shake = ShakeController();

  bool _busy = false;
  bool _greeted = false;

  bool get _onWhatsApp => widget.channel == PhoneCodeScreen.whatsapp;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    say(_onWhatsApp ? context.l10n.nourCodeWhatsApp : context.l10n.nourChecking);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _verify(String code) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .verifyPhone(phone: widget.phone, otp: code, askName: () => askGuestName(context));
      if (mounted) stageCelebrate(l10n.nourLetsGo);
    } catch (e) {
      ref.read(hapticsProvider).wrong();
      _shake.shake();
      _otp.currentState?.clear();
      if (mounted) {
        doodles.startle();
        say(l10n.nourOops, mood: MascotMood.oops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _paste() async {
    final pasted = await _otp.currentState?.pasteFromClipboard() ?? false;
    if (!pasted && mounted) showToast(context, context.l10n.otpPasteEmpty);
  }

  Future<void> _resend() async {
    await ref.read(authControllerProvider.notifier).startPhone(phone: widget.phone);
    if (!mounted) return;
    play(Sfx.notify, volume: 0.5);
    say(context.l10n.nourCodeWhatsApp, mood: MascotMood.cheer, hop: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final countries = ref.watch(phoneCountriesProvider).value ?? PhoneCountries.fallback;
    // Kept whole and left to right inside Arabic text.
    final shown = '\u2066${countries.spaced(widget.phone)}\u2069';
    return AuthStage(
      buddy: buddy,
      cardShake: cardShake,
      doodles: doodles,
      jokes: jokes,
      onBuddyTap: onBuddyTap,
      children: [
        AuthCardTitle(
          title: l10n.otpTitle,
          subtitle: _onWhatsApp ? l10n.phoneCodeBodyWhatsApp(shown) : l10n.phoneCodeBody(shown),
        ),
        const SizedBox(height: LammaSpace.xl),
        OtpField(key: _otp, shake: _shake, onCompleted: _busy ? (_) {} : _verify),
        const SizedBox(height: LammaSpace.sm),
        Center(
          child: TextButton.icon(
            onPressed: _busy ? null : _paste,
            icon: const Icon(LammaIcons.paste, size: 18),
            label: Text(l10n.otpPaste, style: LammaType.labelLg),
          ),
        ),
        SizedBox(
          height: 40,
          child: Center(child: _busy ? const CircularProgressIndicator() : null),
        ),
        ResendCodeButton(
          wait: Duration(seconds: widget.wait),
          hint: _onWhatsApp ? l10n.phoneCodeHint : null,
          onResend: _resend,
        ),
        const SizedBox(height: LammaSpace.sm),
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => context.pop(),
            child: Text(
              l10n.phoneChangeNumber,
              style: LammaType.labelLg.copyWith(color: c.saffronText),
            ),
          ),
        ),
      ],
    );
  }
}
