import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/app_mode/app_mode_controller.dart';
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
import '../../monetization/presentation/premium_gate.dart';
import '../../party_packs/data/party_packs.dart' show playsInParty;
import '../../play/data/answer_way_controller.dart';
import '../../play/data/play_difficulty_controller.dart';
import '../../rooms/presentation/party_options.dart' show AnswerWaySegments;
import '../../topics/presentation/topic_progress.dart';
import '../data/quiz_repository.dart';
import '../domain/mode.dart';
import '../domain/quiz_card.dart';
import '../domain/quiz_detail.dart';
import '../domain/quiz_enums.dart';
import 'format_label.dart';
import 'leaderboard_view.dart';
import 'mode_card.dart';
import 'mode_explainer.dart';
import 'mode_style.dart';

/// Whether the quiz page leads with "Play with friends" and keeps solo play as the second
/// button: on the party side of the app, for a quiz opened on its own.
///
/// [playContext] `SOLO` means "not a Daily Dose or a pack", which are solo by nature; it is
/// not the app mode. A party ruleset ([partyRules]) has no solo play to offer either way.
@visibleForTesting
bool friendsLead({
  required AppMode appMode,
  required bool hostPartyOn,
  required String playContext,
  required bool partyRules,
}) => appMode == AppMode.party && hostPartyOn && playContext == 'SOLO' && !partyRules;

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
    // A party plays question formats only; the others stay solo.
    final hostPartyOn =
        ref.watch(flagProvider(FlagKeys.rooms)) &&
        ref.watch(flagProvider(FlagKeys.party)) &&
        playsInParty(card.format);
    final difficulty = ref.watch(playDifficultyControllerProvider);
    final partyRules = mode?.isParty ?? false;
    final bank = detail.bank;
    // A topic with no round left has nothing to play alone until it gets new questions; a
    // party still can, since a room draws from the whole pool.
    final topicDone = detail.topicFinished;
    // A premium pack the player's plan does not open: its card, and the way to open it in
    // place of every way to play. A room they would host is refused the same.
    final locked = detail.locked;
    // The Daily Dose and party matches run at their own level.
    final showLevel = playContext != 'DAILY' && !partyRules && !topicDone && !locked;
    // Choices or typing is picked here, once for the whole play.
    final showWay =
        mode != null &&
        !partyRules &&
        !topicDone &&
        !locked &&
        !mode.parsed.bingo.enabled &&
        detail.asksWords;
    final answerWay = ref.watch(answerWayControllerProvider);
    final friendsFirst = friendsLead(
      appMode: ref.watch(effectiveAppModeProvider),
      hostPartyOn: hostPartyOn,
      playContext: playContext,
      partyRules: partyRules,
    );
    final VoidCallback? playAlone = mode == null || topicDone || locked
        ? null
        : () => context.push(
            Routes.play(
              card.id,
              mode.ref,
              context: playContext,
              packId: packId,
              difficulty: difficulty.wire,
              answers: showWay ? answerWay.name : null,
            ),
          );
    void playWithFriends() =>
        context.push(Routes.hostParty(quizId: card.id, modeRef: partyRules ? mode!.ref : null));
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
                    child: QuizCover(card: card, radius: LammaRadius.xl, iconSize: 88),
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
                    const SizedBox(height: LammaSpace.sm),
                    StaggerIn(
                      index: 1,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Pill(card.format.label(l10n), emoji: card.format.emoji),
                          if (card.category != null)
                            _Pill(
                              card.category!.localized(arabic),
                              emoji: card.category!.icon ?? '🗂️',
                            ),
                          if (card.difficulty != null)
                            _Pill(
                              // Named as the quiz's, apart from the level the player picks below.
                              l10n.quizDifficultyPill(card.difficulty!.label(l10n)),
                              level: card.difficulty!.mark,
                              tint: c.difficulty(card.difficulty!.wire),
                            ),
                          _Pill(card.questionsLabel(l10n), icon: LammaIcons.question),
                          if (card.isBank)
                            _Pill(
                              l10n.bankPool(bank?.total ?? card.itemCount),
                              icon: LammaIcons.listChecks,
                            ),
                          _Pill(l10n.minutesLong(card.minutes), icon: LammaIcons.timer),
                          _Pill(card.playedLabel(l10n), icon: LammaIcons.playCircle),
                          if (card.ratingCount > 0)
                            _Pill(card.rating.toStringAsFixed(1), emoji: '⭐', numeric: true),
                        ],
                      ),
                    ),
                    if (card.author != null) ...[
                      const SizedBox(height: LammaSpace.sm),
                      _AuthorChip(author: card.author!, isAi: card.isAiGenerated),
                    ],
                    const SizedBox(height: LammaSpace.lg),
                    Text(l10n.modes, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
                    const SizedBox(height: LammaSpace.sm),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _ModeRail(
                modes: [
                  for (final m in detail.modes)
                    if (m.isParty || !m.isRoomOnly) m,
                ],
                selectedRef: modeRef,
                onSelect: (m) {
                  ref.read(hapticsProvider).tap();
                  onMode(m);
                },
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.md,
                  LammaSpace.gutter,
                  LammaSpace.sm,
                ),
                child: Column(
                  children: [
                    if (mode != null) ...[
                      ModeExplainer(
                        mode: mode,
                        // A mix draws its level at the start, so it shows the mode as written.
                        rules: showLevel && difficulty.level != null
                            ? applyDifficulty(mode.parsed, difficulty.level!)
                            : null,
                      ),
                      if (bank != null || best != null || isGuest)
                        const SizedBox(height: LammaSpace.sm),
                    ],
                    if (bank != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: TopicProgressCard(
                          bank: bank,
                          onOtherTopics: () => context.push(Routes.topics),
                        ),
                      ),
                      if (best != null || isGuest) const SizedBox(height: LammaSpace.sm),
                    ],
                    if (best != null)
                      SizedBox(
                        width: double.infinity,
                        child: GlowCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LammaSpace.md,
                            vertical: LammaSpace.sm,
                          ),
                          child: Row(
                            children: [
                              const LammaEmoji('🏅', size: LammaIconSize.lg),
                              const SizedBox(width: LammaSpace.sm),
                              Expanded(
                                child: Text(
                                  l10n.yourBest,
                                  style: LammaType.labelLg.copyWith(color: c.textSecondary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: LammaSpace.sm),
                              Text(
                                '${best.bestScore}',
                                textDirection: TextDirection.ltr,
                                style: LammaType.statLg.copyWith(color: c.saffronText),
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
            // The pinned tabs would otherwise cover the top of each tab.
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverPersistentHeader(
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
            ),
          ],
          body: TabBarView(
            children: [
              _BelowPinnedHeader(child: _AboutTab(detail: detail)),
              _BelowPinnedHeader(
                child: mode == null
                    ? const SizedBox.shrink()
                    : LeaderboardView(quizId: card.id, modeId: mode.id),
              ),
              _BelowPinnedHeader(child: _CommentsTab(quizId: card.id)),
            ],
          ),
        ),
        bottom: DecoratedBox(
          decoration: BoxDecoration(
            color: c.canvas,
            border: Border(top: BorderSide(color: c.hairline)),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: LammaSpace.md),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.md,
                LammaSpace.gutter,
                0,
              ),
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
                    const SizedBox(height: LammaSpace.md),
                  ],
                  if (showWay) ...[
                    AnswerWaySegments(
                      selected: answerWay,
                      onChanged: (w) => ref.read(answerWayControllerProvider.notifier).set(w),
                    ),
                    if (answerWay == AnswerWay.typing && detail.keepsChoices) ...[
                      const SizedBox(height: LammaSpace.xs),
                      Text(
                        l10n.answerWaySoloNote,
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: LammaSpace.md),
                  ],
                  if (locked)
                    PremiumLockedPanel(onOpened: () => ref.invalidate(quizDetailProvider(card.id)))
                  else if (partyRules) ...[
                    if (hostPartyOn)
                      LammaButton(
                        label: l10n.playWithFriends,
                        icon: const Icon(LammaIcons.togetherActive),
                        onPressed: playWithFriends,
                      ),
                  ] else if (topicDone && hostPartyOn)
                    LammaButton(
                      label: l10n.playWithFriends,
                      icon: const Icon(LammaIcons.togetherActive),
                      onPressed: playWithFriends,
                    )
                  else if (!hostPartyOn)
                    LammaButton(
                      label: l10n.playCta,
                      icon: const Icon(LammaIcons.play),
                      onPressed: playAlone,
                    )
                  else if (friendsFirst)
                    _PlayPair(
                      lead: l10n.playWithFriends,
                      leadIcon: LammaIcons.togetherActive,
                      onLead: playWithFriends,
                      second: l10n.appModeSolo,
                      secondFull: l10n.playSolo,
                      onSecond: playAlone,
                    )
                  else
                    _PlayPair(
                      lead: l10n.playCta,
                      leadIcon: LammaIcons.play,
                      onLead: playAlone,
                      second: l10n.withFriendsShort,
                      secondFull: l10n.playWithFriends,
                      onSecond: playWithFriends,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The leading play button and the other way to play. Side by side when both labels fit, the
/// second one short and read out in full; stacked, each with its whole label, when they do not
/// (a narrow phone, a large text size).
class _PlayPair extends StatelessWidget {
  const _PlayPair({
    required this.lead,
    required this.leadIcon,
    required this.onLead,
    required this.second,
    required this.secondFull,
    required this.onSecond,
  });

  final String lead;
  final IconData leadIcon;
  final VoidCallback? onLead;
  final String second;
  final String secondFull;
  final VoidCallback? onSecond;

  @override
  Widget build(BuildContext context) {
    final leadButton = LammaButton(label: lead, icon: Icon(leadIcon), onPressed: onLead);
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            LammaButton.widthFor(context, lead, withIcon: true) +
            LammaSpace.sm +
            LammaButton.widthFor(context, second);
        if (needed <= constraints.maxWidth) {
          return Row(
            children: [
              Expanded(child: leadButton),
              const SizedBox(width: LammaSpace.sm),
              Semantics(
                button: true,
                label: secondFull,
                onTap: onSecond,
                excludeSemantics: true,
                child: LammaButton(
                  label: second,
                  kind: LammaButtonKind.secondary,
                  expand: false,
                  onPressed: onSecond,
                ),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            leadButton,
            const SizedBox(height: LammaSpace.sm),
            LammaButton(
              label: secondFull,
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              onPressed: onSecond,
            ),
          ],
        );
      },
    );
  }
}

/// The quiz's modes as cards; opens scrolled to the selected one (a mode picked on Home
/// may sit third or fourth in the list).
class _ModeRail extends StatefulWidget {
  const _ModeRail({required this.modes, required this.selectedRef, required this.onSelect});

  final List<Mode> modes;
  final String? selectedRef;
  final ValueChanged<Mode> onSelect;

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
              onSelect: () => widget.onSelect(m),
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
    final style = modeStyleOf(context, mode);
    final accent = style.accent;
    return Squishy(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        constraints: const BoxConstraints(minWidth: 128, maxWidth: 184),
        padding: const EdgeInsets.all(10),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: LammaShape.squircle(
            LammaRadius.md,
            side: BorderSide(color: selected ? accent : c.hairline, width: selected ? 2 : 1),
          ),
          shadows: LammaGlow.paper(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LammaEmoji(mode.emoji, size: LammaIconSize.md),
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
            const SizedBox(height: LammaSpace.xs),
            EmojiText(
              style.hook,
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

/// One fact about the quiz as a quiet paper chip: its picture or icon, then the words.
class _Pill extends StatelessWidget {
  const _Pill(this.label, {this.emoji, this.icon, this.level, this.tint, this.numeric = false});

  final String label;
  final String? emoji;
  final IconData? icon;

  /// Leads with this level's mark, in [tint].
  final PlayDifficulty? level;

  /// Colours the edge (the quiz's own difficulty).
  final Color? tint;

  /// A bare number: tabular and left to right.
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final leading = emoji != null || icon != null || level != null;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(leading ? LammaSpace.sm : 10, 5, 10, 5),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: StadiumBorder(side: BorderSide(color: tint?.withValues(alpha: 0.6) ?? c.hairline)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null) LammaEmoji(emoji!, size: LammaIconSize.sm),
          if (icon != null) Icon(icon, size: LammaIconSize.xs, color: c.textMuted),
          if (level != null) LevelMark(level!, color: tint ?? c.textMuted, size: LammaIconSize.xs),
          if (leading) const SizedBox(width: LammaSpace.xs),
          Flexible(
            child: Text(
              label,
              textDirection: numeric ? TextDirection.ltr : null,
              style: (numeric ? LammaType.statSm : LammaType.labelMd).copyWith(
                color: c.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Starts a tab below the bar and tabs that stay pinned over it.
///
/// The overlap handle notifies while the page is being built, so the gap is
/// read during layout, as [SliverOverlapInjector] does, never through a rebuild.
class _BelowPinnedHeader extends SingleChildRenderObjectWidget {
  const _BelowPinnedHeader({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBelowPinned(NestedScrollView.sliverOverlapAbsorberHandleFor(context));

  @override
  void updateRenderObject(BuildContext context, _RenderBelowPinned renderObject) =>
      renderObject.handle = NestedScrollView.sliverOverlapAbsorberHandleFor(context);
}

class _RenderBelowPinned extends RenderShiftedBox {
  _RenderBelowPinned(this._handle) : super(null);

  SliverOverlapAbsorberHandle _handle;

  set handle(SliverOverlapAbsorberHandle value) {
    if (value == _handle) return;
    if (attached) {
      _handle.removeListener(markNeedsLayout);
      value.addListener(markNeedsLayout);
    }
    _handle = value;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _handle.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _handle.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void performLayout() {
    final top = _handle.layoutExtent ?? 0;
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.deflate(EdgeInsets.only(top: top)), parentUsesSize: true);
    (child.parentData! as BoxParentData).offset = Offset(0, top);
    size = constraints.constrain(Size(child.size.width, child.size.height + top));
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
    final l10n = context.l10n;
    final card = detail.card;
    final about = card.about;
    final howTo = card.format.howTo(l10n);
    final tags = card.tags.where(_shownTag).toList();
    final credits = {
      for (final p in detail.preload)
        if (p.attribution?.trim().isNotEmpty ?? false) p.attribution!.trim(),
    }.toList();
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        if (about != null) ...[
          SizedBox(
            width: double.infinity,
            child: Text(
              about,
              textDirection: AppLocale.directionFor(card.lang),
              style: LammaType.bodyLg.copyWith(color: c.textPrimary),
            ),
          ),
          const SizedBox(height: LammaSpace.lg),
        ],
        if (howTo != null) ...[
          Text(l10n.howToPlay, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.sm),
          GlowCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LammaEmoji(card.format.emoji, size: 32),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(howTo, style: LammaType.bodyLg.copyWith(color: c.textPrimary)),
                ),
              ],
            ),
          ),
          const SizedBox(height: LammaSpace.lg),
        ],
        if (tags.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final t in tags) _Pill(t, icon: LammaIcons.hash)],
          ),
        if (credits.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          Text(l10n.pictureCredits, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.sm),
          for (final credit in credits)
            Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.xs),
              child: Text(credit, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
            ),
        ],
      ],
    );
  }

  /// Tags the catalogue and the test fixtures use to find a quiz, not for players.
  static bool _shownTag(String t) =>
      !t.startsWith('fixture:') && !t.startsWith('catalog:') && t != 'party';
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
    if (!await ensureAccount(context, ref, AccountAction.comment) || !mounted) return;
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
                leading: const Icon(LammaIcons.delete),
                title: Text(l10n.deleteComment),
                onTap: () => Navigator.pop(ctx, 'delete'),
              )
            else
              ListTile(
                leading: const Icon(LammaIcons.flag),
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
                      const SizedBox(height: LammaSpace.sm),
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
                    separatorBuilder: (_, _) => const SizedBox(height: LammaSpace.sm),
                    itemBuilder: (context, i) {
                      final cm = page.items[i];
                      return GlowCard(
                        onTap: () => _commentActions(cm),
                        padding: const EdgeInsets.all(LammaSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cm.author?.name ?? '',
                              style: LammaType.labelLg.copyWith(color: c.saffronText),
                            ),
                            const SizedBox(height: LammaSpace.xs),
                            Text(cm.body, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            0,
            LammaSpace.gutter,
            LammaSpace.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  decoration: InputDecoration(hintText: context.l10n.commentHint, isDense: true),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: LammaSpace.sm),
              IconButton.filled(
                tooltip: context.l10n.sendComment,
                onPressed: _sending ? null : _send,
                icon: const Icon(LammaIcons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The byline, tappable to the creator page when they have a username.
class _AuthorChip extends StatelessWidget {
  const _AuthorChip({required this.author, required this.isAi});

  final Author author;
  final bool isAi;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final username = author.username;
    final color = username == null ? c.textSecondary : c.lagoon;
    final byline = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(isAi ? LammaIcons.sparkle : LammaIcons.edit, size: LammaIconSize.xs, color: color),
        const SizedBox(width: LammaSpace.xs),
        Flexible(
          child: Text(
            isAi ? context.l10n.writtenByAi : author.name,
            style: LammaType.labelMd.copyWith(
              color: color,
              decoration: username == null ? null : TextDecoration.underline,
              decorationColor: c.lagoon,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    if (username == null || isAi) return byline;
    return Squishy(
      onTap: () => context.push(Routes.creator(username)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LammaSpace.xs),
        child: byline,
      ),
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
      icon: const Icon(LammaIcons.more),
      onSelected: (v) => _on(context, v),
      itemBuilder: (_) => [
        _item('rate', LammaIcons.star, l10n.rateQuiz),
        if (!isGuest) _item('playlist', LammaIcons.playlist, l10n.addToPlaylist),
        _item('share', LammaIcons.share, l10n.shareQuiz),
        _item('report', LammaIcons.flag, l10n.report),
      ],
    );
  }

  static PopupMenuItem<String> _item(String value, IconData icon, String label) => PopupMenuItem(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: LammaIconSize.md),
        const SizedBox(width: LammaSpace.md),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
