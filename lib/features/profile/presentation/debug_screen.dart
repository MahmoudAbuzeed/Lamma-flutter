import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/app_mode/app_mode_controller.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/socket_state.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// Developer tools: token corruption, flag overrides, socket probe.
class DebugScreen extends ConsumerStatefulWidget {
  const DebugScreen({super.key});

  @override
  ConsumerState<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends ConsumerState<DebugScreen> {
  String _log = '';

  void _append(String s) => setState(() => _log = '$s\n$_log');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final flags = ref.watch(featureFlagsControllerProvider);
    final socket = ref.watch(socketStateProvider).value;
    final auth = ref.read(authControllerProvider.notifier);
    return LammaScaffold(
      appBar: LammaAppBar(title: context.l10n.debugMenu),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          Text(
            'socket: ${switch (socket) {
              SocketConnected(:final hello) => 'connected as ${hello.userId}',
              SocketConnecting() => 'connecting',
              SocketFailed(:final code, :final reason) => 'failed $code ($reason)',
              _ => 'disconnected',
            }}',
            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: LammaSpace.md),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              _Btn('corrupt access token', () {
                auth.debugCorruptAccessToken();
                _append('access token corrupted; next call must refresh');
              }),
              _Btn('break refresh token', () async {
                await auth.debugBreakRefreshToken();
                _append('refresh token broken; next 401 signs out');
              }),
              _Btn('GET /auth/me', () async {
                try {
                  await auth.refreshMe();
                  _append('me ok');
                } catch (e) {
                  _append('me failed: $e');
                  if (mounted) showError(this.context, e);
                }
              }),
              _Btn('room:join nope', () async {
                final s = ref.read(gameSocketProvider);
                if (s == null) return _append('no socket');
                final ack = await s.emitAck('room:join', {'code': 'nope'});
                _append('ack: $ack');
              }),
              _Btn('ping', () async {
                final rtt = await ref.read(gameSocketProvider)?.ping();
                _append('rtt: $rtt ms');
              }),
              _Btn('confetti', () => ConfettiBurst.show(context)),
              _Btn('forget app mode', () async {
                await ref.read(appModeControllerProvider.notifier).clear();
                _append('app mode cleared; Home asks again');
              }),
              _Btn('spam 429', () async {
                final api = ref.read(apiClientProvider);
                var errors = 0;
                await Future.wait(
                  List.generate(
                    40,
                    (_) => api.get('/feature-flags', parse: (_) {}).catchError((Object e) {
                      errors++;
                      if (errors == 1 && mounted) showError(this.context, e);
                    }),
                  ),
                );
                _append('spam done, $errors errors');
              }),
            ],
          ),
          const SizedBox(height: LammaSpace.lg),
          Text(
            'flags (tap to override)',
            style: LammaType.labelLg.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: LammaSpace.sm),
          Wrap(
            spacing: LammaSpace.sm,
            runSpacing: LammaSpace.sm,
            children: [
              for (final k in FlagKeys.all)
                FilterChip(
                  label: Text(k),
                  selected: flags.isOn(k),
                  onSelected: (v) =>
                      ref.read(featureFlagsControllerProvider.notifier).setOverride(k, v),
                ),
            ],
          ),
          const SizedBox(height: LammaSpace.lg),
          Text(
            _log,
            style: LammaType.bodySm.copyWith(color: c.textMuted, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LammaButton(
    label: label,
    kind: LammaButtonKind.secondary,
    size: LammaButtonSize.md,
    expand: false,
    onPressed: onTap,
  );
}
