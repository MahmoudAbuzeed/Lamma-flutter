import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/data/subscription_repository.dart';
import '../../play/data/play_difficulty_controller.dart';
import '../../quiz/data/quiz_repository.dart';
import '../data/rooms_repository.dart';

/// Host a party: name, privacy, size and call options, then the lobby. A quiz
/// and mode passed in (from a quiz page) are already picked in the lobby.
class CreateRoomScreen extends ConsumerStatefulWidget {
  const CreateRoomScreen({super.key, this.quizId, this.modeRef, this.difficulty});

  final String? quizId;
  final String? modeRef;

  /// Preselects the level (`EASY | MEDIUM | HARD | RANDOM`), else the device's last choice.
  final String? difficulty;

  @override
  ConsumerState<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends ConsumerState<CreateRoomScreen> {
  final _title = TextEditingController();
  bool _public = false;
  int _maxPlayers = 8;
  bool _lateJoin = true;
  bool _video = false;
  bool _creating = false;
  PlayDifficulty _difficulty = PlayDifficulty.medium;

  @override
  void initState() {
    super.initState();
    _difficulty =
        PlayDifficulty.tryParse(widget.difficulty) ?? ref.read(playDifficultyControllerProvider);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create(int cap) async {
    setState(() => _creating = true);
    try {
      final state = await ref
          .read(roomsRepositoryProvider)
          .create(
            title: _title.text.trim(),
            lang: ref.read(localeControllerProvider).wire,
            visibility: _public ? 'PUBLIC' : 'PRIVATE',
            settings: {
              'maxPlayers': _maxPlayers.clamp(2, cap),
              'allowLateJoin': _lateJoin,
              'videoEnabled': _video && !_public,
              'nextQuizId': ?widget.quizId,
              'nextModeId': ?(widget.quizId == null ? null : widget.modeRef),
              'nextDifficulty': _difficulty.wire,
            },
          );
      ref
        ..invalidate(myRoomsProvider)
        ..read(analyticsProvider).track(
          'party_create',
          props: {
            'visibility': _public ? 'PUBLIC' : 'PRIVATE',
            'maxPlayers': _maxPlayers,
            'difficulty': _difficulty.wire,
          },
        );
      if (mounted) context.pushReplacement(Routes.room(state.room.id));
    } catch (e) {
      if (mounted) showError(context, e);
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
    final cap = (ref.watch(entitlementsProvider).value?.maxPlayers ?? 8).clamp(2, 12);
    final players = _maxPlayers.clamp(2, cap);
    final card = widget.quizId == null
        ? null
        : ref.watch(quizDetailProvider(widget.quizId!)).value?.card;
    return LammaScaffold(
      accent: c.coral,
      appBar: LammaAppBar(title: l10n.hostParty),
      body: ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [
          if (card != null) ...[
            QuizCardTile(card: card, horizontal: true),
            const SizedBox(height: LammaSpace.lg),
          ],
          LammaTextField(
            label: l10n.roomTitle,
            hint: l10n.roomTitleHint,
            controller: _title,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: LammaSpace.lg),
          if (publicOn) ...[
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(LammaIcons.lock),
                  label: Text(l10n.roomPrivate),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(LammaIcons.globe),
                  label: Text(l10n.roomPublic),
                ),
              ],
              selected: {_public},
              onSelectionChanged: (v) => setState(() => _public = v.first),
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              _public ? l10n.roomPublicHint : l10n.roomPrivateHint,
              style: LammaType.labelMd.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: LammaSpace.lg),
          ],
          DifficultyPicker(
            value: _difficulty,
            onChanged: (d) {
              setState(() => _difficulty = d);
              ref.read(playDifficultyControllerProvider.notifier).set(d);
            },
          ),
          const SizedBox(height: LammaSpace.lg),
          RowGroup(
            children: [
              LammaListRow(
                icon: LammaIcons.users,
                title: l10n.maxPlayers,
                subtitle: cap < 12 ? l10n.roomSizeCap(cap) : null,
                trailing: Text(
                  '$players',
                  style: LammaType.statMd.copyWith(color: c.textPrimary),
                  textDirection: TextDirection.ltr,
                ),
              ),
              Slider(
                value: players.toDouble(),
                min: 2,
                max: cap.toDouble(),
                divisions: cap > 2 ? cap - 2 : null,
                label: '$players',
                onChanged: cap > 2 ? (v) => setState(() => _maxPlayers = v.round()) : null,
              ),
              LammaSwitchRow(
                icon: LammaIcons.signIn,
                title: l10n.lateJoin,
                value: _lateJoin,
                onChanged: (v) => setState(() => _lateJoin = v),
              ),
              if (videoOn)
                _public
                    ? LammaListRow(
                        icon: LammaIcons.videoOff,
                        title: l10n.videoCalls,
                        subtitle: l10n.videoPublicHint,
                        trailing: const Switch(value: false, onChanged: null),
                      )
                    : LammaSwitchRow(
                        icon: LammaIcons.video,
                        title: l10n.videoCalls,
                        value: _video,
                        onChanged: (v) => setState(() => _video = v),
                      ),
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
            onPressed: _creating ? null : () => _create(cap),
          ),
        ),
      ),
    );
  }
}
