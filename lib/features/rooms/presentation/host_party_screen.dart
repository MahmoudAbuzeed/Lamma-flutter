import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show AnswerWay;

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../monetization/presentation/paywall.dart';
import '../../party_packs/data/party_packs.dart' show playsInParty;
import '../../play/data/play_difficulty_controller.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/play_alone.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'game_setup.dart';
import 'party_options.dart';
import 'pinned_rooms.dart';
import 'room_size_picker.dart';

/// Host a party on one quiz: the mode, how many questions, how long each one runs, who can
/// join. Creating it opens the lobby with all of that already chosen. The pack can be played
/// alone from here too, with no room.
class HostPartyScreen extends ConsumerStatefulWidget {
  const HostPartyScreen({super.key, this.quizId, this.modeRef});

  final String? quizId;

  /// The mode to open on; a party unless the quiz page named another.
  final String? modeRef;

  @override
  ConsumerState<HostPartyScreen> createState() => _HostPartyScreenState();
}

class _HostPartyScreenState extends ConsumerState<HostPartyScreen> {
  final _title = TextEditingController();
  late String? _quizId = widget.quizId;
  bool _public = false;

  /// The game the room opens with. A null count plays the whole quiz, and one the host has
  /// not chosen follows the quiz's length.
  late RoomSettings _game = RoomSettings(
    nextModeId: widget.modeRef ?? 'party',
    nextItemSeconds: ItemSecondsOption.initial,
    nextDifficulty: ref.read(playDifficultyControllerProvider).wire,
  );
  bool _countChosen = false;

  /// Null is a room with no player limit.
  int? _maxPlayers = 8;
  bool _lateJoin = true;
  bool _video = false;

  /// A private room on the players' home list ("Show on home").
  bool _listed = true;
  bool _more = false;

  /// The room stays when everyone leaves.
  bool _pinned = false;
  bool _creating = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickQuiz() async {
    final card = await context.push<QuizCard>(Routes.partyQuizPicker);
    if (card == null || !mounted) return;
    setState(() {
      _quizId = card.id;
      _countChosen = false;
    });
  }

  void _patchGame(Map<String, dynamic> patch) => setState(() {
    _game = RoomSettings.fromJson({..._game.toJson(), ...patch});
    if (patch.containsKey('nextItemCount')) _countChosen = true;
  });

  Future<void> _create(int? size, RoomSettings game, {required bool party}) async {
    final quizId = _quizId;
    if (quizId == null) return;
    if (!await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _creating = true);
    final typing = game.answerWay == AnswerWay.typing;
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(
            title: _title.text.trim(),
            lang: ref.read(localeControllerProvider).wire,
            visibility: _public ? 'PUBLIC' : 'PRIVATE',
            settings: {
              'maxPlayers': size,
              'allowLateJoin': _lateJoin,
              'videoEnabled': _video && !_public && size != null,
              if (!_public && ref.read(flagProvider(FlagKeys.roomLobby))) 'listed': _listed,
              'nextQuizId': quizId,
              'nextModeId': game.nextModeId,
              // Kept for any mode: the host can still turn the room to a party.
              ...tablePartySettings(),
              'nextItemCount': ?game.nextItemCount,
              'nextItemSeconds': game.nextItemSeconds,
              if (!party) 'nextDifficulty': game.nextDifficulty,
              if (typing) 'nextAnswerWay': game.nextAnswerWay,
            },
          );
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track(
          'party_create',
          props: {
            'visibility': _public ? 'PUBLIC' : 'PRIVATE',
            'maxPlayers': size ?? 'unlimited',
            'mode': game.nextModeId ?? 'party',
            'itemCount': game.nextItemCount ?? 'all',
            'itemSeconds': game.nextItemSeconds ?? ItemSecondsOption.initial,
            'answerWay': game.answerWay.name,
          },
        );
      if (_pinned && mounted) {
        await pinNewRoom(context, ref, roomId: state.room.id, name: _title.text.trim());
      }
      if (mounted) context.pushReplacement(Routes.room(state.room.id));
    } catch (e) {
      if (!mounted) return;
      if (!await offerUpgrade(context, ref, e, source: PaywallSource.roomSize) && mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final publicOn = ref.watch(flagProvider(FlagKeys.publicRooms));
    final videoOn = ref.watch(flagProvider(FlagKeys.videoRooms));
    // Until the plan has loaded, offer what the free plan allows.
    final plan = ref.watch(entitlementsProvider).value ?? const Entitlements();
    final planMax = plan.maxPlayers;
    final size = roomSizeWithin(_maxPlayers, planMax);
    final quizId = _quizId;
    final detail = quizId == null ? null : ref.watch(quizDetailProvider(quizId)).value;
    final card = detail?.card;
    final quizItems = card?.itemCount ?? 0;
    // A quiz page can send a format a party cannot play; it is named, not hosted.
    final soloOnly = card != null && !playsInParty(card.format);
    // The mode stays when the pack changes, unless the new one does not have it.
    final modes = card == null
        ? null
        : ref.watch(roomModesProvider(format: card.format.wire)).value;
    final mode = modes == null ? null : modeIn(modes, _game.nextModeId);
    final party = mode?.isParty ?? _game.nextModeId == 'party';
    final game = _game.copyWith(
      nextModeId: mode?.ref ?? _game.nextModeId,
      nextItemCount: ItemCountOption.within(
        _countChosen ? _game.nextItemCount : ItemCountOption.initial(quizItems),
        quizItems,
      ),
    );
    return LammaScaffold(
      accent: c.coral,
      appBar: LammaAppBar(title: l10n.hostParty),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          if (card != null)
            QuizCardTile(card: card, horizontal: true, onTap: _pickQuiz)
          else if (quizId == null)
            LammaButton(
              label: l10n.pickQuiz,
              icon: const Icon(LammaIcons.category),
              kind: LammaButtonKind.secondary,
              onPressed: _pickQuiz,
            )
          else
            const Padding(
              padding: EdgeInsets.all(LammaSpace.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (soloOnly) ...[
            const SizedBox(height: LammaSpace.sm),
            Text(l10n.soloOnlyQuiz, style: LammaType.labelMd.copyWith(color: c.wrong)),
          ],
          const SizedBox(height: LammaSpace.xl),
          if (detail != null && !soloOnly)
            GameSetup(detail: detail, settings: game, onPatch: _patchGame),
          RoomNameAndPin(
            name: _title,
            pinned: _pinned,
            onPinned: (v) => setState(() => _pinned = v),
          ),
          const SizedBox(height: LammaSpace.lg),
          if (publicOn) ...[
            PartyOption(
              title: l10n.whoCanJoin,
              note: _public ? l10n.roomPublicHint : l10n.roomPrivateHint,
              child: PartySegments<bool>(
                values: const [false, true],
                selected: _public,
                label: (v) => v ? l10n.roomPublic : l10n.roomPrivate,
                onChanged: (v) => setState(() => _public = v),
              ),
            ),
            const SizedBox(height: LammaSpace.lg),
          ],
          RowGroup(
            children: [
              LammaListRow(
                icon: LammaIcons.tune,
                title: l10n.moreOptions,
                trailing: Icon(
                  _more ? LammaIcons.chevronUp : LammaIcons.chevronDown,
                  color: c.textSecondary,
                ),
                onTap: () => setState(() => _more = !_more),
              ),
              if (_more) ...[
                RoomSizeRow(
                  size: size,
                  planMax: planMax,
                  launchPerk: plan.isLaunchPerk(Capability.biggerRooms),
                  onUpgrade: ref.watch(storeOpenProvider)
                      ? () => showPaywall(context, ref, source: PaywallSource.roomSize)
                      : null,
                ),
                RoomSizeSlider(
                  size: size,
                  planMax: planMax,
                  onChanged: (v) => setState(() => _maxPlayers = v),
                ),
                LammaSwitchRow(
                  icon: LammaIcons.signIn,
                  title: l10n.lateJoin,
                  value: _lateJoin,
                  onChanged: (v) => setState(() => _lateJoin = v),
                ),
                if (videoOn)
                  _public || size == null
                      ? LammaListRow(
                          icon: LammaIcons.videoOff,
                          title: l10n.videoCalls,
                          subtitle: _public ? l10n.videoPublicHint : l10n.videoUnlimitedHint,
                          trailing: const Switch(value: false, onChanged: null),
                        )
                      : LammaSwitchRow(
                          icon: LammaIcons.video,
                          title: l10n.videoCalls,
                          value: _video,
                          onChanged: (v) => setState(() => _video = v),
                        ),
                if (!_public && ref.watch(flagProvider(FlagKeys.roomLobby)))
                  LammaSwitchRow(
                    icon: LammaIcons.home,
                    title: l10n.showOnHome,
                    subtitle: l10n.showOnHomeHint,
                    value: _listed,
                    onChanged: (v) => setState(() => _listed = v),
                  ),
              ],
            ],
          ),
        ],
      ),
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.sm,
            LammaSpace.gutter,
            LammaSpace.sm,
          ),
          child: PlayPair(
            lead: l10n.createParty,
            leadIcon: LammaIcons.confetti,
            leadLoading: _creating,
            onLead: _creating || quizId == null || soloOnly
                ? null
                : () => _create(size, game, party: party),
            second: l10n.appModeSolo,
            secondFull: l10n.playSolo,
            onSecond: quizId == null
                ? null
                : () => playPackAlone(context, ref, quizId, detail: detail, picked: mode),
          ),
        ),
      ),
    );
  }
}
