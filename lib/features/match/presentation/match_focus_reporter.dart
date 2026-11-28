import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../data/match_controller.dart';

/// Tells the server when the app leaves and comes back during a live match
/// (`match:focus`), and tells the player on return what leaving cost.
///
/// Listens for hidden and shown, never inactive alone: a call banner or
/// Control Center is not leaving the app.
class MatchFocusReporter extends ConsumerStatefulWidget {
  const MatchFocusReporter({required this.matchId, required this.child, super.key});

  final String matchId;
  final Widget child;

  @override
  ConsumerState<MatchFocusReporter> createState() => _MatchFocusReporterState();
}

class _MatchFocusReporterState extends ConsumerState<MatchFocusReporter> {
  late final AppLifecycleListener _lifecycle;
  DateTime? _hiddenAt;

  /// The answer to the report sent on the way out; it may only arrive once
  /// the app is back, or never if the socket was already down.
  Future<bool>? _leaving;
  bool _markedBefore = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onShow: _onShow);
    // Keeps the match alive for the trip out and back, whatever the screen
    // under this one watches.
    ref.listenManual(matchControllerProvider(widget.matchId).select((s) => s.me), (_, _) {});
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  MatchController get _notifier => ref.read(matchControllerProvider(widget.matchId).notifier);

  void _onHide() {
    final m = ref.read(matchControllerProvider(widget.matchId));
    _hiddenAt = DateTime.now();
    _markedBefore = m.leftApp.contains(m.me);
    _leaving = _notifier.appFocus(focused: false);
  }

  Future<void> _onShow() async {
    final since = _hiddenAt;
    if (since == null) return;
    _hiddenAt = null;
    final awayMs = DateTime.now().difference(since).inMilliseconds;
    final back = _notifier.appFocus(focused: true, awayMs: awayMs);
    final left = await (_leaving ?? Future.value(false));
    final counted = await back || left;
    _leaving = null;
    if (!mounted || _markedBefore || !counted) return;
    final l10n = context.l10n;
    final party = ref.read(matchControllerProvider(widget.matchId)).isParty;
    showToast(context, party ? l10n.leftAppPartySeen : l10n.leftAppLiveLost);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
