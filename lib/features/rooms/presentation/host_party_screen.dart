import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show AnswerWay, PartyFlow;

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
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/quiz_card.dart';
import '../data/rooms_repository.dart';
import '../domain/room_models.dart';
import 'party_options.dart';
import 'pinned_rooms.dart';
import 'room_size_picker.dart';

/// The settings a room is created with for a party played around a table:
/// the host answers too and paces every step.
Map<String, dynamic> tablePartySettings() => {
  'nextPartyFlow': PartyFlow.table.wire,
  'nextHostPlays': true,
};

/// Host a party on one quiz: who can join, how many questions, how long each
/// one runs. Creating it opens the lobby with all of that already chosen.
class HostPartyScreen extends ConsumerStatefulWidget {
  const HostPartyScreen({super.key, this.quizId, this.modeRef});

  final String? quizId;

  /// The party mode to play; the official one unless a quiz page named another.
  final String? modeRef;

  @override
  ConsumerState<HostPartyScreen> createState() => _HostPartyScreenState();
}

class _HostPartyScreenState extends ConsumerState<HostPartyScreen> {
  final _title = TextEditingController();
  late String? _quizId = widget.quizId;
  bool _public = false;

  /// Null plays the whole quiz; unset until the quiz's length is known.
  int? _count;
  bool _countChosen = false;
  int _seconds = ItemSecondsOption.initial;
  AnswerWay _answerWay = AnswerWay.choices;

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

  Future<void> _create(int? size, int quizItems) async {
    final quizId = _quizId;
    if (quizId == null) return;
    if (!await ensureGuestName(context, ref) || !mounted) return;
    setState(() => _creating = true);
    final count = ItemCountOption.within(_countFor(quizItems), quizItems);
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
              'nextModeId': widget.modeRef ?? 'party',
              ...tablePartySettings(),
              'nextItemCount': ?count,
              'nextItemSeconds': _seconds,
              if (_answerWay == AnswerWay.typing) 'nextAnswerWay': _answerWay.name,
            },
          );
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track(
          'party_create',
          props: {
            'visibility': _public ? 'PUBLIC' : 'PRIVATE',
            'maxPlayers': size ?? 'unlimited',
            'itemCount': count ?? 'all',
            'itemSeconds': _seconds,
            'answerWay': _answerWay.name,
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

  /// The host's count, or the one a party starts with for this quiz.
  int? _countFor(int quizItems) => _countChosen ? _count : ItemCountOption.initial(quizItems);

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
          ItemCountOption(
            quizItems: quizItems,
            selected: _countFor(quizItems),
            onChanged: (n) => setState(() {
              _count = n;
              _countChosen = true;
            }),
          ),
          const SizedBox(height: LammaSpace.lg),
          ItemSecondsOption(selected: _seconds, onChanged: (s) => setState(() => _seconds = s)),
          const SizedBox(height: LammaSpace.lg),
          if (detail == null || detail.asksWords) ...[
            AnswerWayOption(selected: _answerWay, onChanged: (w) => setState(() => _answerWay = w)),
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
          child: LammaButton(
            label: l10n.createParty,
            icon: const Icon(LammaIcons.confetti),
            loading: _creating,
            onPressed: _creating || quizId == null || soloOnly
                ? null
                : () => _create(size, quizItems),
          ),
        ),
      ),
    );
  }
}
