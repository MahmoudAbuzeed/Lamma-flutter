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
import '../../../shared/widgets/widgets.dart';
import '../../aflam/domain/aflam_models.dart' show aflamModeRef;
import '../../discover/data/discover_repository.dart';
import '../../games/data/games_repository.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/games_shelf.dart';
import '../../home/presentation/widgets/home_entrance.dart';
import '../../home/presentation/widgets/missions_card.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../monetization/presentation/premium_section.dart';
import '../../nearby/data/nearby_access.dart';
import '../../nearby/presentation/nearby_rooms_sheet.dart';
import '../../party_packs/data/party_packs.dart' show partyFormatsQuery;
import '../../progress/data/progress_repository.dart';
import '../../progress/domain/progress.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../riddles/data/riddles_repository.dart';
import '../../riddles/presentation/riddles_card.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/friends_strip.dart';
import '../data/pending_invites.dart';
import '../data/rooms_repository.dart';
import '../domain/evening.dart';
import '../domain/room_models.dart';
import 'evening_views.dart';
import 'join_code_card.dart';
import 'lobby_rooms_section.dart';
import 'party_hero.dart';
import 'pinned_rooms.dart';
import 'waiting_strip.dart';

/// Home in party mode (لمّة): everything played with other people. From the top: what is
/// waiting for the player now (invitations, a room of theirs in a match), hosting a party,
/// joining one by its code, the rooms they pinned, the other games, then friends, missions and rooms. A sliver, so
/// it sits under Home's header and switch.
class PartyHome extends ConsumerStatefulWidget {
  const PartyHome({super.key});

  /// Pull-to-refresh for this side of Home.
  static Future<void> refresh(WidgetRef ref) async {
    ref
      ..invalidate(myRoomsProvider)
      ..invalidate(publicRoomsProvider)
      ..invalidate(lobbyRoomsProvider)
      ..invalidate(premiumPicksProvider)
      ..invalidate(gamesProvider)
      ..invalidate(riddleMonthProvider)
      ..read(socialVersionProvider.notifier).bump();
    if (ref.read(flagProvider(FlagKeys.rooms))) await ref.read(myRoomsProvider.future);
  }

  @override
  ConsumerState<PartyHome> createState() => _PartyHomeState();
}

class _PartyHomeState extends ConsumerState<PartyHome> {
  /// A room in a match: it is waiting for its player at the top of the page.
  /// A pinned room others are playing in without them keeps its place among the pinned ones.
  static bool _isLive(RoomSummary room) => room.status == 'IN_MATCH' && room.seated;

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

  bool _opening = false;

  /// Aflam is a pack of its own: a room made to play it, with no quiz to pick, opened
  /// on its lobby (sides, target, camera check). Video is on, so it keeps the default
  /// player cap.
  Future<void> _hostAflam() =>
      _openRoom({'nextModeId': aflamModeRef, 'videoEnabled': true}, 'aflam_create');

  /// A night of four games has nothing to pick either.
  Future<void> _hostEvening() => _openRoom({'nextModeId': eveningModeRef}, 'evening_create');

  Future<void> _openRoom(Map<String, dynamic> settings, String event) async {
    if (_opening) return;
    if (!await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _opening = true);
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(lang: ref.read(localeControllerProvider).wire, settings: settings);
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track(event);
      if (mounted) unawaited(context.push(Routes.room(state.room.id)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
    final live = [
      for (final r in mine)
        if (_isLive(r)) r,
    ];
    final pinned = [
      for (final r in mine)
        if (r.isPinned && !_isLive(r)) r,
    ];
    final idle = [
      for (final r in mine)
        if (!r.isPinned && !_isLive(r)) r,
    ];
    // First of the games: it plays four of them from one tap.
    final Widget Function(bool tile)? evening =
        roomsOn && ref.watch(flagProvider(FlagKeys.roomEvening))
        ? (tile) => FeatureCard(
            key: const ValueKey('evening-entry'),
            emoji: eveningEmoji,
            hue: PaneHue.teal,
            title: l10n.eveningTitle,
            subtitle: l10n.eveningLine,
            tile: tile,
            onTap: _opening ? null : _hostEvening,
          )
        : null;
    final Widget Function(bool tile)? aflam = aflamOn
        ? (tile) => FeatureCard(
            key: const ValueKey('aflam-entry'),
            emoji: '🎬',
            hue: PaneHue.indigo,
            title: l10n.aflamTitle,
            subtitle: l10n.aflamTagline,
            tile: tile,
            onTap: _opening ? null : _hostAflam,
          )
        : null;
    final Widget Function(bool tile)? showdown = showdownOn
        ? (tile) => FeatureCard(
            emoji: '⚔️',
            hue: PaneHue.ember,
            title: l10n.showdownTitle,
            subtitle: l10n.showdownSubtitle,
            tile: tile,
            onTap: () => context.push(Routes.showdown),
          )
        : null;
    // The games of the shelf first, the newest thing to play together.
    final shelf = roomsOn
        ? [
            for (final e in ref.watch(gamesProvider).value ?? const <GameEntry>[])
              if (e.room) ?e.game,
          ]
        : const <GameKey>[];
    final games = [
      ?evening,
      for (final g in shelf) (bool tile) => GameCard(game: g, tile: tile),
      ?aflam,
      ?showdown,
    ];

    // Sections are dealt in the order they are listed. Each keeps its state by name when
    // another arrives above it (an invitation while a code is being typed).
    var order = 0;
    Widget entry(String id, Widget child, {bool gutter = true, bool edgeToEdge = false}) =>
        HomeEntry(
          key: ValueKey('party-$id'),
          index: order++,
          edgeToEdge: edgeToEdge,
          child: gutter ? _Gutter(child: child) : child,
        );
    const gap = SizedBox(height: LammaSpace.md);
    const sectionGap = SizedBox(height: LammaSpace.xl);
    return SliverList.list(
      children: [
        if (invites.isNotEmpty || live.isNotEmpty) ...[
          entry('waiting', WaitingStrip(invites: invites, liveRooms: live), gutter: false),
          gap,
        ],
        if (hostPartyOn)
          entry('hero', PartyHero(onHost: _hostParty))
        else if (roomsOn)
          entry(
            'create',
            LammaButton(
              label: l10n.createRoom,
              icon: const Icon(LammaIcons.add),
              onPressed: () => context.push(Routes.createRoom()),
            ),
          ),
        if (roomsOn) ...[gap, entry('join', const JoinCodeCard())],
        if (ref.watch(nearbyRoomsAvailableProvider)) ...[
          gap,
          entry('nearby', const NearbyRoomsEntry()),
        ],
        // The month's riddles have a table for each pinned room, so they sit by them.
        if (ref.watch(riddleMonthProvider).value != null) ...[
          gap,
          entry('riddles', const RiddlesCard()),
        ],
        if (pinned.isNotEmpty) ...[
          sectionGap,
          entry('pinned', PinnedRoomsSection(rooms: pinned), gutter: false),
        ],
        if (games.isNotEmpty) ...[
          // Alone on the page (Showdown with no rooms) a game needs no title over it.
          if (roomsOn) ...[
            sectionGap,
            entry('games-title', SectionHeader(title: l10n.moreGames), gutter: false),
            const SizedBox(height: LammaSpace.sm),
          ],
          entry('games', GameGrid(cards: games)),
        ],
        if (hostPartyOn)
          entry(
            'premium',
            PremiumPicks(
              formats: partyFormatsQuery,
              padding: const EdgeInsets.only(top: LammaSpace.xl),
              onPick: _hostPack,
              onSeeAll: () => context.push(Routes.premium),
            ),
            gutter: false,
            edgeToEdge: true,
          ),
        sectionGap,
        entry('friends', const FriendsStrip(), gutter: false),
        if (missions.isNotEmpty) ...[
          sectionGap,
          entry(
            'missions',
            MissionsCard(
              missions: missions,
              onPlay: showdownOn && showdownMission
                  ? () => context.push(Routes.showdown)
                  : _hostParty,
            ),
            gutter: false,
          ),
        ],
        if (packsOn) ...[
          sectionGap,
          entry(
            'packs',
            GlowCard(
              padding: EdgeInsets.zero,
              child: LammaListRow(
                icon: LammaIcons.listChecks,
                title: l10n.myPacks,
                subtitle: l10n.makePackBody,
                onTap: () => context.push(Routes.myPacks),
              ),
            ),
          ),
        ],
        if (idle.isNotEmpty) ...[
          sectionGap,
          entry('rooms-title', SectionHeader(title: l10n.myRooms), gutter: false),
          const SizedBox(height: LammaSpace.sm),
          for (final r in idle) entry('room-${r.id}', RoomTile(room: r)),
        ],
        if (lobby.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          entry(
            'lobby-title',
            SectionHeader(title: l10n.lobbyRooms, subtitle: l10n.lobbyRoomsHint),
            gutter: false,
          ),
          const SizedBox(height: LammaSpace.sm),
          for (final r in lobby) entry('lobby-${r.id}', LobbyRoomTile(room: r)),
        ],
        if (public.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          entry('public-title', SectionHeader(title: l10n.publicRooms), gutter: false),
          const SizedBox(height: LammaSpace.sm),
          for (final r in public) entry('public-${r.id}', RoomTile(room: r)),
        ],
        if (roomsOn && mine.isEmpty && public.isEmpty && lobby.isEmpty && invites.isEmpty)
          entry('empty', EmptyState(mascotSize: 80, title: l10n.emptyRooms), gutter: false),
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
