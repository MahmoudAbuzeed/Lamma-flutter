import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/head_to_head_repository.dart';
import '../domain/head_to_head.dart';

const _hue = PaneHue.teal;

/// My record against one player: the score, the games behind it, and the
/// reset, which happens only when both of us agree to it.
class HeadToHeadScreen extends ConsumerStatefulWidget {
  const HeadToHeadScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<HeadToHeadScreen> createState() => _HeadToHeadScreenState();
}

class _HeadToHeadScreenState extends ConsumerState<HeadToHeadScreen> {
  Paged<HeadToHeadGame>? _games;
  Object? _gamesError;
  bool _loadingGames = false;
  bool _busy = false;

  /// Bumped on every reload so a slow page from before a reset is dropped.
  int _generation = 0;
  StreamSubscription<GameEvent>? _sub;

  @override
  void initState() {
    super.initState();
    // A reset empties the games, whoever gave the second yes.
    ref
      ..listenManual(headToHeadVersionProvider, (_, _) => _loadGames())
      ..listenManual(gameSocketProvider, (_, socket) {
        unawaited(_sub?.cancel());
        _sub = socket?.events.listen(_onEvent);
      }, fireImmediately: true);
    _loadGames();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  /// A no has no notification of its own; the other answers come as a banner.
  void _onEvent(GameEvent e) {
    if (e is! HeadToHeadResetEvent || e.userId != widget.userId || e.status != 'DECLINED') return;
    final name = (e.headToHead?['user'] as Map<String, dynamic>?)?['name'] as String? ?? '';
    if (mounted) showToast(context, context.l10n.h2hResetDeclined(name));
  }

  Future<void> _loadGames({bool more = false}) async {
    if (_loadingGames && more) return;
    final generation = more ? _generation : ++_generation;
    setState(() {
      _loadingGames = true;
      if (!more) _gamesError = null;
    });
    try {
      final next = await ref
          .read(headToHeadRepositoryProvider)
          .games(widget.userId, cursor: more ? _games?.nextCursor : null);
      if (!mounted || generation != _generation) return;
      setState(() => _games = more && _games != null ? _games!.append(next) : next);
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (more) {
        showError(context, e);
      } else {
        setState(() => _gamesError = e);
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _loadingGames = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(headToHeadWithProvider(widget.userId));
    await _loadGames();
  }

  /// One step of the reset; [said] words the toast from where it left the pair.
  Future<void> _act(
    Future<HeadToHead> Function(HeadToHeadWith pair) step,
    String Function(HeadToHead next) said,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await step(ref.read(headToHeadWithProvider(widget.userId).notifier));
      if (mounted) showToast(context, said(next));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// My yes. It waits for theirs, unless theirs was already there.
  Future<void> _agree(String name) {
    final l10n = context.l10n;
    return _act(
      (pair) => pair.agree(),
      (next) => next.waitsForThem ? l10n.h2hResetSent(name) : l10n.h2hResetDone,
    );
  }

  Future<void> _ask(String name) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.h2hResetConfirmTitle(name)),
        content: Text(l10n.h2hResetConfirmBody(name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.h2hResetAsk)),
        ],
      ),
    );
    if (ok == true && mounted) await _agree(name);
  }

  Future<void> _drop() {
    final l10n = context.l10n;
    return _act((pair) => pair.drop(), (_) => l10n.h2hResetDropped);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final pair = ref.watch(headToHeadWithProvider(widget.userId));
    final me = ref.watch(authControllerProvider.select((s) => s.user));
    final games = _games;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.h2hTitle),
      body: pair.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(LammaSpace.xl),
            child: Text(
              describeError(context, e),
              style: LammaType.bodyLg.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (h) {
          final name = h.user.name;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 400 && (games?.hasMore ?? false) && !_loadingGames) {
                  _loadGames(more: true);
                }
                return false;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  _ScorePane(pair: h, myName: me?.name ?? '', myAvatar: me?.avatarUrl),
                  if (h.reset != null || h.record.played > 0) ...[
                    const SizedBox(height: LammaSpace.md),
                    _ResetCard(
                      pair: h,
                      busy: _busy,
                      onAsk: () => _ask(name),
                      onAgree: () => _agree(name),
                      onDrop: _drop,
                    ),
                  ],
                  const SizedBox(height: LammaSpace.lg),
                  if (games == null)
                    _gamesError == null
                        ? const Center(child: CircularProgressIndicator())
                        : Center(
                            child: TextButton(onPressed: _loadGames, child: Text(l10n.retry)),
                          )
                  else if (games.items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg),
                      child: Text(
                        l10n.h2hNoGames,
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    )
                  else ...[
                    RowGroup(
                      title: l10n.h2hGamesTitle,
                      children: [for (final g in games.items) _GameRow(game: g)],
                    ),
                    if (_loadingGames)
                      const Padding(
                        padding: EdgeInsets.all(LammaSpace.lg),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The screen's one pane: the two players with the score between them, mine
/// on my side.
class _ScorePane extends StatelessWidget {
  const _ScorePane({required this.pair, required this.myName, this.myAvatar});

  final HeadToHead pair;
  final String myName;
  final String? myAvatar;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = context.pane(_hue).on;
    final r = pair.record;
    final since = pair.since;
    final number = LammaType.numberScore.copyWith(color: on);
    final notes = [
      l10n.h2hPlayed(r.played),
      if (r.draws > 0) l10n.h2hDraws(r.draws),
      if (r.together > 0) l10n.h2hTogether(r.together),
    ];
    return GlassPane(
      hue: _hue,
      hero: true,
      glowAt: Alignment.center,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _Side(label: l10n.h2hYou, name: myName, imageUrl: myAvatar, on: on),
              ),
              Expanded(
                flex: 4,
                // Two long numbers shrink together instead of pushing the players out.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${r.wins}', style: number),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm),
                        child: Text(':', style: number.copyWith(color: on.withValues(alpha: 0.7))),
                      ),
                      Text('${r.losses}', style: number),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: _Side(
                  label: pair.user.name,
                  name: pair.user.name,
                  imageUrl: pair.user.avatarUrl,
                  on: on,
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.md),
          Text(
            notes.join(' · '),
            style: LammaType.labelLg.copyWith(color: on),
            textAlign: TextAlign.center,
          ),
          if (since != null) ...[
            const SizedBox(height: LammaSpace.xs),
            Text(
              l10n.h2hSince(
                DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
                    .format(since.toLocal()),
              ),
              style: LammaType.labelMd.copyWith(color: on.withValues(alpha: 0.8)),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.label, required this.name, required this.on, this.imageUrl});

  /// The line under the picture; [name] only draws the picture's letter.
  final String label;
  final String name;
  final String? imageUrl;
  final Color on;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      UserAvatar(name: name, imageUrl: imageUrl, size: 56),
      const SizedBox(height: LammaSpace.sm),
      Text(
        label,
        style: LammaType.titleMd.copyWith(color: on),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
    ],
  );
}

/// Where the reset stands: nothing asked, mine waiting, or theirs waiting for me.
class _ResetCard extends StatelessWidget {
  const _ResetCard({
    required this.pair,
    required this.busy,
    required this.onAsk,
    required this.onAgree,
    required this.onDrop,
  });

  final HeadToHead pair;
  final bool busy;
  final VoidCallback onAsk;
  final VoidCallback onAgree;
  final VoidCallback onDrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final name = pair.user.name;
    if (pair.asksMe) {
      return GlowCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.h2hResetAsked(name), style: LammaType.titleMd.copyWith(color: c.textPrimary)),
            const SizedBox(height: LammaSpace.xs),
            Text(l10n.h2hResetAskedBody, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            const SizedBox(height: LammaSpace.md),
            Row(
              children: [
                Expanded(
                  child: LammaButton(
                    label: l10n.decline,
                    kind: LammaButtonKind.secondary,
                    size: LammaButtonSize.md,
                    onPressed: busy ? null : onDrop,
                  ),
                ),
                const SizedBox(width: LammaSpace.sm),
                Expanded(
                  child: LammaButton(
                    label: l10n.h2hResetAgree,
                    size: LammaButtonSize.md,
                    loading: busy,
                    onPressed: busy ? null : onAgree,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    if (pair.waitsForThem) {
      return GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
        child: Row(
          children: [
            Icon(LammaIcons.hourglass, size: LammaIconSize.md, color: c.textSecondary),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Text(
                l10n.h2hResetWaiting(name),
                style: LammaType.bodyMd.copyWith(color: c.textPrimary),
              ),
            ),
            TextButton(onPressed: busy ? null : onDrop, child: Text(l10n.h2hResetTakeBack)),
          ],
        ),
      );
    }
    return LammaButton(
      label: l10n.h2hReset,
      icon: const Icon(LammaIcons.replay),
      kind: LammaButtonKind.secondary,
      size: LammaButtonSize.md,
      loading: busy,
      onPressed: busy ? null : onAsk,
    );
  }
}

class _GameRow extends StatelessWidget {
  const _GameRow({required this.game});

  final HeadToHeadGame game;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final (icon, tint, label) = switch (game.result) {
      HeadToHeadOutcome.win => (LammaIcons.trophy, c.correct, l10n.h2hWon),
      HeadToHeadOutcome.loss => (LammaIcons.close, c.wrong, l10n.h2hLost),
      HeadToHeadOutcome.draw => (LammaIcons.remove, c.textSecondary, l10n.h2hDrawn),
      HeadToHeadOutcome.together => (LammaIcons.users, c.lilac, l10n.h2hSameTeam),
      HeadToHeadOutcome.other => (LammaIcons.gamepad, c.textMuted, null),
    };
    final ended = game.endedAt;
    final under = [
      ?label,
      if (ended != null)
        DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(ended.toLocal()),
      ?game.modeName,
    ];
    // With teams the points are a team's, not a player's: the mark says how it went.
    final points = game.me.team == null && game.them.team == null;
    final number = LammaType.statMd.copyWith(color: c.textPrimary);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(
              color: tint.withValues(alpha: 0.14),
              shape: LammaShape.squircle(LammaRadius.sm),
            ),
            child: Icon(icon, size: LammaIconSize.md, color: tint),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.title,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  under.join(' · '),
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (points) ...[
            const SizedBox(width: LammaSpace.sm),
            Text('${game.me.score}', style: number),
            Text(' : ', style: number.copyWith(color: c.textMuted)),
            Text('${game.them.score}', style: number),
          ],
        ],
      ),
    );
  }
}
