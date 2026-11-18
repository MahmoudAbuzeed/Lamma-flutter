import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../community/data/community_repository.dart';
import '../../community/presentation/community_widgets.dart';
import '../../play/data/play_difficulty_controller.dart';
import '../data/quiz_repository.dart';
import '../domain/mode.dart';
import '../domain/quiz_card.dart';
import '../domain/quiz_detail.dart';
import '../domain/quiz_enums.dart';
import 'format_label.dart';
import 'leaderboard_view.dart';
import 'mode_card.dart';

class QuizDetailScreen extends ConsumerStatefulWidget {
  const QuizDetailScreen({
    required this.quizId,
    super.key,
    this.playContext = 'SOLO',
    this.packId,
    this.initialModeRef,
  });

  final String quizId;

  /// `SOLO`, `DAILY` (opened from the Daily Dose) or `PACK` (from an AI pack).
  final String playContext;
  final String? packId;
  final String? initialModeRef;

  @override
  ConsumerState<QuizDetailScreen> createState() => _QuizDetailScreenState();
}

class _QuizDetailScreenState extends ConsumerState<QuizDetailScreen> {
  String? _modeRef;

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(quizDetailProvider(widget.quizId));
    return detail.when(
      loading: () => const LammaScaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => LammaScaffold(
        appBar: const LammaAppBar(),
        body: Center(child: Text(describeError(context, e))),
      ),
      data: (d) => _Body(
        detail: d,
        modeRef:
            _modeRef ??
            (widget.initialModeRef == null ? null : d.modeByRef(widget.initialModeRef!)?.ref) ??
            d.defaultMode?.ref,
        onMode: (m) => setState(() => _modeRef = m.ref),
        playContext: widget.playContext,
        packId: widget.packId,
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.detail,
    required this.modeRef,
    required this.onMode,
    required this.playContext,
    this.packId,
  });

  final QuizDetail detail;
  final String? modeRef;
  final ValueChanged<Mode> onMode;
  final String playContext;
  final String? packId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final card = detail.card;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final mode = modeRef == null ? null : detail.modeByRef(modeRef!);
    final best = mode == null ? null : detail.bestFor(mode.id);
    final isGuest = ref.watch(authControllerProvider.select((s) => s.isGuest));
    final partyOn =
        ref.watch(flagProvider(FlagKeys.rooms)) && ref.watch(flagProvider(FlagKeys.party));
    final difficulty = ref.watch(playDifficultyControllerProvider);
    // The Daily Dose and party matches run at their own level.
    final showLevel = playContext != 'DAILY' && !(mode?.isParty ?? false);
    return DefaultTabController(
      length: 3,
      child: LammaScaffold(
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverAppBar(
              // Opaque so the pinned bar hides content scrolled beneath it; the page's own top
              // colour keeps it seamless with the background when expanded.
              backgroundColor: LammaBackground.topColor(context),
              surfaceTintColor: Colors.transparent,
              expandedHeight: 240,
              pinned: true,
              automaticallyImplyLeading: false,
              leading: const LammaBackButton(),
              actions: [
                FavoriteButton(quizId: card.id),
                _QuizMenu(quizId: card.id, title: card.title, isGuest: isGuest),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Padding(
                  // Below the status bar and the toolbar, so the actions never sit on the cover.
                  padding: EdgeInsets.fromLTRB(
                    LammaSpace.gutter,
                    MediaQuery.paddingOf(context).top + kToolbarHeight,
                    LammaSpace.gutter,
                    LammaSpace.sm,
                  ),
                  child: Hero(
                    tag: 'cover-${card.id}',
                    child: QuizCover(card: card, radius: LammaRadius.lg, emojiSize: 56),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StaggerIn(
                      index: 0,
                      child: SizedBox(
                        width: double.infinity,
                        child: Text(
                          card.title,
                          textDirection: AppLocale.directionFor(card.lang),
                          style: LammaType.displayMd.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    StaggerIn(
                      index: 1,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Pill(card.format.chip(l10n)),
                          if (card.category != null)
                            _Pill(
                              '${card.category!.icon ?? '🗂️'} ${card.category!.localized(arabic)}',
                            ),
                          if (card.difficulty != null)
                            _Pill(
                              '${card.difficulty!.emoji} ${card.difficulty!.label(l10n)}',
                              color: c.difficulty(card.difficulty!.wire),
                            ),
                          _Pill('❓ ${l10n.items(card.itemCount)}'),
                          _Pill('⏱️ ${card.minutes}′'),
                          _Pill('▶️ ${l10n.plays(card.plays)}'),
                          if (card.ratingCount > 0) _Pill('⭐ ${card.rating.toStringAsFixed(1)}'),
                        ],
                      ),
                    ),
                    if (card.author != null) ...[
                      const SizedBox(height: 8),
                      _AuthorChip(author: card.author!, isAi: card.isAiGenerated),
                    ],
                    const SizedBox(height: 16),
                    Text(l10n.modes, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ModeRail(
                modes: detail.modes,
                selectedRef: modeRef,
                bestFor: detail.bestFor,
                onSelect: (m) {
                  ref.read(hapticsProvider).tap();
                  onMode(m);
                },
                onFlipped: () => ref.read(hapticsProvider).light(),
                onPlay: (m) {
                  onMode(m);
                  context.push(
                    Routes.play(
                      card.id,
                      m.ref,
                      context: playContext,
                      packId: packId,
                      difficulty: difficulty.wire,
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 12, LammaSpace.gutter, 8),
                child: Column(
                  children: [
                    if (best != null)
                      SizedBox(
                        width: double.infinity,
                        child: GlowCard(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              const Text('🏅', style: TextStyle(fontSize: 18)),
                              const SizedBox(width: 8),
                              Text(
                                l10n.yourBest,
                                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              ),
                              const Spacer(),
                              Text(
                                '${best.bestScore}',
                                style: LammaType.displaySm.copyWith(color: c.saffronText),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (isGuest) ...[
                      if (best != null) const SizedBox(height: LammaSpace.sm),
                      SignInBanner(body: l10n.guestNudge),
                    ],
                  ],
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabsHeader(
                TabBar(
                  tabs: [
                    Tab(text: l10n.about),
                    Tab(text: l10n.leaderboard),
                    Tab(text: l10n.comments),
                  ],
                ),
                c.canvas,
              ),
            ),
          ],
          body: TabBarView(
            children: [
              _AboutTab(detail: detail),
              mode == null
                  ? const SizedBox.shrink()
                  : LeaderboardView(quizId: card.id, modeId: mode.id),
              _CommentsTab(quizId: card.id),
            ],
          ),
        ),
        bottom: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showLevel) ...[
                  DifficultyPicker(
                    value: difficulty,
                    showHeader: false,
                    onChanged: (d) => ref.read(playDifficultyControllerProvider.notifier).set(d),
                  ),
                  const SizedBox(height: LammaSpace.sm),
                ],
                Row(
                  children: [
                    if (!(mode?.isParty ?? false))
                      Expanded(
                        child: LammaButton(
                          label: l10n.playCta,
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: mode == null
                              ? null
                              : () => context.push(
                                  Routes.play(
                                    card.id,
                                    mode.ref,
                                    context: playContext,
                                    packId: packId,
                                    difficulty: difficulty.wire,
                                  ),
                                ),
                        ),
                      ),
                    if (partyOn) ...[
                      if (!(mode?.isParty ?? false)) const SizedBox(width: LammaSpace.sm),
                      Flexible(
                        flex: (mode?.isParty ?? false) ? 1 : 0,
                        child: LammaButton(
                          label: l10n.playWithFriends,
                          icon: const Icon(Icons.groups_rounded),
                          kind: (mode?.isParty ?? false)
                              ? LammaButtonKind.primary
                              : LammaButtonKind.secondary,
                          expand: mode?.isParty ?? false,
                          onPressed: () => context.push(
                            Routes.createRoom(
                              quizId: card.id,
                              modeRef: (mode?.isParty ?? false) ? mode!.ref : 'party',
                              difficulty: difficulty.wire,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The quiz's modes as cards; opens scrolled to the selected one (a mode picked on Home
/// may sit third or fourth in the list).
class _ModeRail extends StatefulWidget {
  const _ModeRail({
    required this.modes,
    required this.selectedRef,
    required this.bestFor,
    required this.onSelect,
    required this.onFlipped,
    required this.onPlay,
  });

  final List<Mode> modes;
  final String? selectedRef;
  final MyBest? Function(String modeId) bestFor;
  final ValueChanged<Mode> onSelect;
  final VoidCallback onFlipped;
  final ValueChanged<Mode> onPlay;

  @override
  State<_ModeRail> createState() => _ModeRailState();
}

class _ModeRailState extends State<_ModeRail> {
  ScrollController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl != null) return;
    final index = widget.modes.indexWhere((m) => m.ref == widget.selectedRef);
    const step = ModeCard.railWidth + LammaSpace.md;
    final viewport = MediaQuery.sizeOf(context).width;
    final centred = index * step + LammaSpace.gutter - (viewport - ModeCard.railWidth) / 2;
    _ctrl = ScrollController(initialScrollOffset: index <= 0 ? 0 : centred.clamp(0, 1e6));
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: ModeCard.railHeight(context),
      child: ListView.separated(
        controller: _ctrl,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
        itemCount: widget.modes.length,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
        itemBuilder: (context, i) {
          final m = widget.modes[i];
          return StaggerIn(
            index: i,
            horizontal: true,
            child: ModeCard(
              mode: m,
              selected: m.ref == widget.selectedRef,
              best: widget.bestFor(m.id),
              onSelect: () => widget.onSelect(m),
              onFlipped: (_) => widget.onFlipped(),
              onPlay: m.isParty ? null : () => widget.onPlay(m),
            ),
          );
        },
      ),
    );
  }
}

class ModeChip extends StatelessWidget {
  const ModeChip({required this.mode, required this.selected, super.key, this.onTap});

  final Mode mode;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        constraints: const BoxConstraints(minWidth: 128, maxWidth: 184),
        padding: const EdgeInsets.all(10),
        decoration: ShapeDecoration(
          color: selected ? c.saffron.withValues(alpha: 0.16) : c.surface,
          shape: LammaShape.squircle(
            LammaRadius.md,
            side: BorderSide(color: selected ? c.saffron : c.outline, width: selected ? 2 : 1),
          ),
          shadows: selected ? LammaGlow.soft(context) : const [],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(mode.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    mode.name,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              mode.ruleTagLine,
              style: LammaType.labelSm.copyWith(color: c.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: StadiumBorder(side: BorderSide(color: color?.withValues(alpha: 0.6) ?? c.outline)),
      ),
      child: Text(text, style: LammaType.labelMd.copyWith(color: color ?? c.textSecondary)),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  const _TabsHeader(this.tabBar, this.color);

  final TabBar tabBar;
  final Color color;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      ColoredBox(color: color, child: tabBar);

  @override
  bool shouldRebuild(_TabsHeader oldDelegate) =>
      oldDelegate.tabBar != tabBar || oldDelegate.color != color;
}

class _AboutTab extends StatelessWidget {
  const _AboutTab({required this.detail});

  final QuizDetail detail;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final card = detail.card;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        if (card.description != null && card.description!.isNotEmpty)
          SizedBox(
            width: double.infinity,
            child: Text(
              card.description!,
              textDirection: AppLocale.directionFor(card.lang),
              style: LammaType.bodyLg.copyWith(color: c.textSecondary),
            ),
          ),
        const SizedBox(height: 16),
        if (card.tags.where((t) => !t.startsWith('fixture:')).isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in card.tags.where((t) => !t.startsWith('fixture:'))) _Pill('# $t'),
            ],
          ),
      ],
    );
  }
}

class _CommentsTab extends ConsumerStatefulWidget {
  const _CommentsTab({required this.quizId});

  final String quizId;

  @override
  ConsumerState<_CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends ConsumerState<_CommentsTab> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _ctrl.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(communityRepositoryProvider).addComment(widget.quizId, body);
      _ctrl.clear();
      ref.invalidate(quizCommentsProvider(widget.quizId));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _commentActions(Comment cm) async {
    final l10n = context.l10n;
    final myId = ref.read(authControllerProvider).user?.id;
    final mine = cm.author?.id != null && cm.author?.id == myId;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mine)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(l10n.deleteComment),
                onTap: () => Navigator.pop(ctx, 'delete'),
              )
            else
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(l10n.report),
                onTap: () => Navigator.pop(ctx, 'report'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'report') {
      await showReportSheet(context, target: ReportTarget.comment, targetId: cm.id);
      return;
    }
    try {
      await ref.read(communityRepositoryProvider).deleteComment(cm.id);
      ref.invalidate(quizCommentsProvider(widget.quizId));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final comments = ref.watch(quizCommentsProvider(widget.quizId));
    return Column(
      children: [
        Expanded(
          child: comments.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(describeError(context, e))),
            data: (page) => page.items.isEmpty
                // Scrolls so the empty state fits the short tab body above the keyboard.
                ? ListView(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    children: [
                      const Center(child: Mascot(size: 72, mood: MascotMood.idle)),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.noComments,
                        textAlign: TextAlign.center,
                        style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    itemCount: page.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final cm = page.items[i];
                      return GlowCard(
                        onTap: () => _commentActions(cm),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cm.author?.name ?? '',
                              style: LammaType.labelLg.copyWith(color: c.saffronText),
                            ),
                            const SizedBox(height: 4),
                            Text(cm.body, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 0, LammaSpace.gutter, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  decoration: InputDecoration(hintText: context.l10n.comments, isDense: true),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "✍️ name", tappable to the creator page when they have a username.
class _AuthorChip extends StatelessWidget {
  const _AuthorChip({required this.author, required this.isAi});

  final Author author;
  final bool isAi;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final username = author.username;
    final text = Text(
      isAi ? '🤖 ${context.l10n.writtenByAi}' : '✍️ ${author.name}',
      style: LammaType.labelMd.copyWith(
        color: username == null ? c.textSecondary : c.lagoon,
        decoration: username == null ? null : TextDecoration.underline,
        decorationColor: c.lagoon,
      ),
    );
    if (username == null || isAi) return text;
    return Squishy(
      onTap: () => context.push(Routes.creator(username)),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: text),
    );
  }
}

/// Rate, add to playlist, share and report.
class _QuizMenu extends StatelessWidget {
  const _QuizMenu({required this.quizId, required this.title, required this.isGuest});

  final String quizId;
  final String title;
  final bool isGuest;

  Future<void> _on(BuildContext context, String action) async {
    switch (action) {
      case 'rate':
        final r = await showRatingSheet(context, quizId);
        if (r != null && context.mounted) showToast(context, context.l10n.ratingThanks);
      case 'playlist':
        await showAddToPlaylistSheet(context, quizId);
      case 'share':
        final link = '${Env.appLinkBase}/quiz/$quizId';
        await SharePlus.instance.share(ShareParams(text: '$title\n$link'));
      case 'report':
        await showReportSheet(context, target: ReportTarget.quiz, targetId: quizId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) => _on(context, v),
      itemBuilder: (_) => [
        PopupMenuItem(value: 'rate', child: Text('⭐  ${l10n.rateQuiz}')),
        if (!isGuest) PopupMenuItem(value: 'playlist', child: Text('📚  ${l10n.addToPlaylist}')),
        PopupMenuItem(value: 'share', child: Text('🔗  ${l10n.shareQuiz}')),
        PopupMenuItem(value: 'report', child: Text('🚩  ${l10n.report}')),
      ],
    );
  }
}
