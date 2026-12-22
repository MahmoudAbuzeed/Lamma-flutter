import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../aflam/domain/aflam_models.dart' show aflamModeRef;
import '../../discover/data/discover_repository.dart';
import '../../home/presentation/widgets/missions_card.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../monetization/presentation/premium_section.dart';
import '../../party_packs/data/party_packs.dart' show partyFormatsQuery;
import '../../progress/data/progress_repository.dart';
import '../../progress/domain/progress.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/friends_strip.dart';
import '../data/pending_invites.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'lobby_rooms_section.dart';
import 'room_code_input.dart';

/// Home in party mode (لمّة): everything played with other people — hosting a party, joining
/// by code, Showdown, friends and rooms. A sliver, so it sits under Home's header and switch.
class PartyHome extends ConsumerStatefulWidget {
  const PartyHome({super.key});

  /// Pull-to-refresh for this side of Home.
  static Future<void> refresh(WidgetRef ref) async {
    ref
      ..invalidate(myRoomsProvider)
      ..invalidate(publicRoomsProvider)
      ..invalidate(lobbyRoomsProvider)
      ..invalidate(premiumPicksProvider)
      ..read(socialVersionProvider.notifier).bump();
    if (ref.read(flagProvider(FlagKeys.rooms))) await ref.read(myRoomsProvider.future);
  }

  @override
  ConsumerState<PartyHome> createState() => _PartyHomeState();
}

class _PartyHomeState extends ConsumerState<PartyHome> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _codeFocus.addListener(_onCodeFocus);
  }

  void _onCodeFocus() => setState(() {});

  @override
  void dispose() {
    _codeFocus
      ..removeListener(_onCodeFocus)
      ..dispose();
    _code.dispose();
    super.dispose();
  }

  /// Hosting starts with the quiz: pick one, then set the party up around it.
  Future<void> _hostParty() async {
    final card = await context.push<QuizCard>(Routes.partyQuizPicker);
    if (card != null && mounted) unawaited(context.push(Routes.hostParty(quizId: card.id)));
  }

  /// A premium pack picked from Home goes straight to setting its party up.
  Future<void> _hostPack(QuizCard card) async {
    if (!await ensurePremiumPack(context, ref, card) || !mounted) return;
    unawaited(context.push(Routes.hostParty(quizId: card.id)));
  }

  bool _startingAflam = false;

  /// Aflam is a pack of its own: a room made to play it, with no quiz to pick, opened
  /// on its lobby (sides, target, camera check). Video is on, so it keeps the default
  /// player cap.
  Future<void> _hostAflam() async {
    if (_startingAflam) return;
    if (!await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _startingAflam = true);
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(
            lang: ref.read(localeControllerProvider).wire,
            settings: {'nextModeId': aflamModeRef, 'videoEnabled': true},
          );
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track('aflam_create');
      if (mounted) unawaited(context.push(Routes.room(state.room.id)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _startingAflam = false);
    }
  }

  /// A room code, or a pasted invite link (which keeps its invite code).
  void _join(String input) {
    final path = roomJoinPath(input);
    if (path != null) context.push(path);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final showdownOn = ref.watch(flagProvider(FlagKeys.showdown));
    final roomsOn = ref.watch(flagProvider(FlagKeys.rooms));
    final hostPartyOn = roomsOn && ref.watch(flagProvider(FlagKeys.party));
    final packsOn = hostPartyOn && ref.watch(flagProvider(FlagKeys.studio));
    // Aflam is played on camera: no entry while the server has no calls or video rooms.
    final aflamOn =
        roomsOn &&
        ref.watch(flagProvider(FlagKeys.aflam)) &&
        ref.watch(flagProvider(FlagKeys.voiceCalls)) &&
        ref.watch(flagProvider(FlagKeys.videoRooms));
    ref.watch(pendingInvitesProvider);
    final invites = roomsOn
        ? ref.read(pendingInvitesProvider.notifier).fresh
        : const <PendingInvite>[];
    final publicOn = ref.watch(flagProvider(FlagKeys.publicRooms));
    // With the home list on, it takes the public rooms' place and adds listed private ones;
    // rooms the player is in already show under their own rooms.
    final lobbyOn = roomsOn && ref.watch(flagProvider(FlagKeys.roomLobby));
    final mine = roomsOn ? (ref.watch(myRoomsProvider).value ?? const []) : const <RoomSummary>[];
    final lobby = lobbyOn
        ? [
            for (final r in ref.watch(lobbyRoomsProvider).value?.items ?? const <LobbyRoom>[])
              if (r.access != LobbyAccess.member) r,
          ]
        : const <LobbyRoom>[];
    final public = roomsOn && publicOn && !lobbyOn
        ? (ref.watch(publicRoomsProvider).value?.items ?? const [])
        : const <RoomSummary>[];
    // Missions counted in rooms live here; the Solo side shows the rest.
    final missions = ref.watch(flagProvider(FlagKeys.dailyDose))
        ? [
            for (final m in ref.watch(dailyProvider).value?.missions ?? const <Mission>[])
              if (m.isPartySide) m,
          ]
        : const <Mission>[];
    final showdownMission = missions.any((m) => m.metric == 'showdown_wins');
    return SliverList.list(
      children: [
        if (hostPartyOn)
          _Gutter(
            child: StaggerIn(
              index: 0,
              child: FeatureCard(
                emoji: '🎉',
                hero: true,
                hue: PaneHue.ruby,
                title: l10n.hostParty,
                subtitle: l10n.hostPartyBody,
                onTap: _hostParty,
              ),
            ),
          )
        else if (roomsOn)
          _Gutter(
            child: StaggerIn(
              index: 0,
              child: LammaButton(
                label: l10n.createRoom,
                icon: const Icon(LammaIcons.add),
                onPressed: () => context.push(Routes.createRoom()),
              ),
            ),
          ),
        if (hostPartyOn)
          PremiumPicks(
            formats: partyFormatsQuery,
            padding: const EdgeInsets.only(top: LammaSpace.lg, bottom: LammaSpace.xs),
            onPick: _hostPack,
            onSeeAll: () => context.push(Routes.premium),
          ),
        if (aflamOn) ...[
          const SizedBox(height: LammaSpace.md),
          _Gutter(
            child: StaggerIn(
              index: 1,
              child: FeatureCard(
                key: const ValueKey('aflam-entry'),
                emoji: '🎬',
                hue: PaneHue.indigo,
                title: l10n.aflamTitle,
                subtitle: l10n.aflamTagline,
                onTap: _startingAflam ? null : _hostAflam,
              ),
            ),
          ),
        ],
        if (roomsOn) ...[
          const SizedBox(height: LammaSpace.md),
          _Gutter(
            child: StaggerIn(
              index: 1,
              child: GlowCard(
                // One point less under the 2 pt focus ring, so the field does not shift.
                padding: EdgeInsets.all(_codeFocus.hasFocus ? LammaSpace.xs - 1 : LammaSpace.xs),
                borderSide: _codeFocus.hasFocus ? BorderSide(color: c.saffronText, width: 2) : null,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        focusNode: _codeFocus,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [AsciiDigitsFormatter(), RoomCodeFormatter()],
                        textDirection: TextDirection.ltr,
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
                          prefixIcon: Icon(
                            LammaIcons.hash,
                            size: LammaIconSize.md,
                            color: c.textMuted,
                          ),
                          prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        ),
                        onSubmitted: _join,
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _code,
                      builder: (context, value, _) => LammaButton(
                        key: const ValueKey('join-room'),
                        label: l10n.join,
                        kind: LammaButtonKind.secondary,
                        size: LammaButtonSize.md,
                        expand: false,
                        onPressed: roomJoinPath(value.text) == null
                            ? null
                            : () => _join(value.text),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (packsOn) ...[
          const SizedBox(height: LammaSpace.md),
          _Gutter(
            child: StaggerIn(
              index: 2,
              child: GlowCard(
                padding: EdgeInsets.zero,
                child: LammaListRow(
                  icon: LammaIcons.listChecks,
                  title: l10n.myPacks,
                  subtitle: l10n.makePackBody,
                  trailing: Icon(LammaIcons.chevronEnd, color: c.textMuted),
                  onTap: () => context.push(Routes.myPacks),
                ),
              ),
            ),
          ),
        ],
        if (showdownOn) ...[
          const SizedBox(height: LammaSpace.lg),
          _Gutter(
            child: StaggerIn(
              index: 2,
              child: FeatureCard(
                emoji: '⚔️',
                hue: PaneHue.ember,
                title: l10n.showdownTitle,
                subtitle: l10n.showdownSubtitle,
                onTap: () => context.push(Routes.showdown),
              ),
            ),
          ),
        ],
        if (missions.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.xl),
          MissionsCard(
            missions: missions,
            onPlay: showdownOn && showdownMission
                ? () => context.push(Routes.showdown)
                : _hostParty,
          ),
        ],
        const SizedBox(height: LammaSpace.xl),
        const FriendsStrip(),
        if (invites.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.xl),
          SectionHeader(title: l10n.invitations, badge: invites.length),
          const SizedBox(height: LammaSpace.sm),
          for (final (i, inv) in invites.indexed)
            _Gutter(
              child: StaggerIn(
                index: i,
                child: _InviteTile(invite: inv),
              ),
            ),
        ],
        if (mine.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.xl),
          SectionHeader(title: l10n.myRooms),
          const SizedBox(height: LammaSpace.sm),
          for (final (i, r) in mine.indexed)
            _Gutter(
              child: StaggerIn(
                index: i,
                child: _RoomTile(room: r),
              ),
            ),
        ],
        if (lobby.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          SectionHeader(title: l10n.lobbyRooms, subtitle: l10n.lobbyRoomsHint),
          const SizedBox(height: LammaSpace.sm),
          for (final (i, r) in lobby.indexed)
            _Gutter(
              child: StaggerIn(
                index: i,
                child: LobbyRoomTile(room: r),
              ),
            ),
        ],
        if (public.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          SectionHeader(title: l10n.publicRooms),
          const SizedBox(height: LammaSpace.sm),
          for (final (i, r) in public.indexed)
            _Gutter(
              child: StaggerIn(
                index: i,
                child: _RoomTile(room: r),
              ),
            ),
        ],
        if (roomsOn && mine.isEmpty && public.isEmpty && lobby.isEmpty && invites.isEmpty)
          EmptyState(mascotSize: 80, title: l10n.emptyRooms),
      ],
    );
  }
}

class _Gutter extends StatelessWidget {
  const _Gutter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
    child: child,
  );
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});

  final RoomSummary room;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final live = room.status == 'IN_MATCH';
    final tone = live ? c.coral : c.correct;
    final meta = LammaType.statSm.copyWith(color: c.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.all(LammaSpace.md),
        onTap: () => context.push(Routes.room(room.id)),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: tone.withValues(alpha: 0.14),
                shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
              ),
              child: Icon(
                live ? LammaIcons.live : LammaIcons.users,
                size: LammaIconSize.md,
                color: tone,
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.title ?? room.code,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      Text(room.code, style: meta, textDirection: TextDirection.ltr),
                      const SizedBox(width: LammaSpace.md),
                      Icon(LammaIcons.users, size: LammaIconSize.xs, color: c.textMuted),
                      const SizedBox(width: LammaSpace.xs),
                      Text('${room.members}', style: meta, textDirection: TextDirection.ltr),
                    ],
                  ),
                ],
              ),
            ),
            if (room.myRole == 'HOST') ...[
              const SizedBox(width: LammaSpace.sm),
              const LammaEmoji('👑', size: LammaIconSize.md),
            ],
            const SizedBox(width: LammaSpace.sm),
            Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

class _InviteTile extends ConsumerWidget {
  const _InviteTile({required this.invite});

  final PendingInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final title =
        invite.title ??
        l10n.invitedBy(
          invite.fromName == null || invite.fromName!.isEmpty
              ? l10n.invitedSomeone
              : invite.fromName!,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsetsDirectional.fromSTEB(
          LammaSpace.md,
          LammaSpace.sm,
          LammaSpace.xs,
          LammaSpace.sm,
        ),
        child: Row(
          children: [
            LammaEmoji(invite.kind == 'match_starting' ? '⏱' : '🎉', size: 32),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (invite.body != null && invite.body!.isNotEmpty)
                    Text(
                      invite.body!,
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            LammaButton(
              label: l10n.join,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: () =>
                  context.push(Routes.roomByCode(invite.roomCode, invite: invite.inviteCode)),
            ),
            IconButton(
              tooltip: l10n.dismiss,
              visualDensity: VisualDensity.compact,
              onPressed: () => ref.read(pendingInvitesProvider.notifier).dismiss(invite.roomCode),
              icon: Icon(LammaIcons.close, size: LammaIconSize.md, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
