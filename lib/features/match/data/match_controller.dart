import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/socket/game_event.dart';
import '../../play/domain/answer_payload.dart';
import '../domain/match_models.dart';

part 'match_controller.freezed.dart';
part 'match_controller.g.dart';

@freezed
abstract class LiveMatchState with _$LiveMatchState {
  const factory LiveMatchState({
    MatchStarted? started,
    @Default(PhaseInfo()) PhaseInfo phase,
    MatchItem? item,
    MatchReveal? reveal,
    @Default(<Standing>[]) List<Standing> standings,
    MatchPodium? podium,
    HostLine? hostLine,
    @Default(0) int answered,
    @Default(0) int total,
    AnswerPayload? myAnswer,
    String? answerStatus,
    int? myAnswerMs,
    String? buzzWinnerId,
    @Default(<String>{}) Set<String> eliminated,
    LiveBingoCard? bingo,
    Map<String, dynamic>? recap,
    int? wager,
    @Default(false) bool wagerAccepted,
    @Default(<String, int>{}) Map<String, int> teams,
    @Default(false) bool spectating,
    Map<String, dynamic>? rules,
    @Default(0) int hostLineSeq,
  }) = _LiveMatchState;

  const LiveMatchState._();

  MatchPhase get phaseKind => phase.kind;
  bool get canAnswer => phaseKind == MatchPhase.question && myAnswer == null && !spectating;
  int get itemCount => phase.itemCount == 0 ? (started?.itemCount ?? 0) : phase.itemCount;
  int get itemTimeMs => item?.timeLimitMs ?? started?.itemTimeMs ?? 15000;

  DateTime? get endsAt =>
      phase.endsAt == null ? null : DateTime.fromMillisecondsSinceEpoch(phase.endsAt!);

  Standing? standingOf(String userId) {
    for (final s in standings) {
      if (s.userId == userId) return s;
    }
    return null;
  }
}

/// Mirrors one live match from `match:*` events. The socket already drops
/// stale `seq`s; this controller only applies in order.
@riverpod
class MatchController extends _$MatchController {
  StreamSubscription<GameEvent>? _sub;
  static const _uuid = Uuid();
  String? _answerId;

  @override
  LiveMatchState build(String matchId) {
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.events.listen(_onEvent);
    ref.onDispose(() => _sub?.cancel());
    return const LiveMatchState();
  }

  String get _me => ref.read(authControllerProvider).user?.id ?? '';

  /// From `room:join` / `match:resync` / `GET /matches/:id`.
  static AnswerPayload? _payloadOf(Map<String, dynamic>? answer) {
    final payload = answer?['payload'];
    return payload is Map<String, dynamic> ? AnswerPayload.fromJson(payload) : null;
  }

  void applySnapshot(MatchSnapshot snap) {
    ref.read(gameSocketProvider)?.seq.reset(matchId, snap.phaseSeq);
    state = state.copyWith(
      phase: PhaseInfo(
        phase: snap.phase,
        phaseSeq: snap.phaseSeq,
        startedAt: snap.startedAt,
        endsAt: snap.endsAt,
        itemIdx: snap.itemIdx,
        roundIdx: snap.roundIdx,
        itemCount: snap.itemCount,
      ),
      item: snap.item ?? state.item,
      reveal: snap.reveal ?? state.reveal,
      standings: snap.standings.isNotEmpty
          ? snap.standings
          : (snap.players.isNotEmpty ? snap.players : state.standings),
      total: snap.players.isNotEmpty ? snap.players.length : state.total,
      // Answered before dropping: keep the input locked after the resume.
      myAnswer: _payloadOf(snap.myAnswer) ?? state.myAnswer,
      myAnswerMs: (snap.myAnswer?['serverMs'] as num?)?.toInt() ?? state.myAnswerMs,
      bingo: snap.bingo ?? state.bingo,
      rules: snap.rules.isEmpty ? state.rules : snap.rules,
      started:
          state.started ??
          (snap.quiz == null
              ? null
              : MatchStarted(
                  matchId: matchId,
                  quiz: snap.quiz!,
                  mode: snap.mode ?? const {},
                  rules: snap.rules,
                  players: snap.players,
                  itemTimeMs: snap.itemTimeMs,
                )),
    );
  }

  void _onEvent(GameEvent e) {
    if (e is! MatchEvent || e.matchId != matchId) return;
    final d = e.data;
    switch (e.name) {
      case 'match:started':
        final started = MatchStarted.fromJson({...d, 'matchId': matchId});
        state = state.copyWith(
          started: started,
          standings: started.players,
          total: started.players.length,
          rules: started.rules,
          spectating: started.players.every((p) => p.userId != _me),
        );
      case 'match:phase':
        final phase = PhaseInfo.fromJson(d);
        final newItem = phase.itemIdx != state.phase.itemIdx;
        state = state.copyWith(
          phase: phase,
          myAnswer: newItem ? null : state.myAnswer,
          answerStatus: newItem ? null : state.answerStatus,
          myAnswerMs: newItem ? null : state.myAnswerMs,
          reveal: newItem ? null : state.reveal,
          buzzWinnerId: newItem ? null : state.buzzWinnerId,
          answered: newItem ? 0 : state.answered,
          wager: newItem ? null : state.wager,
          wagerAccepted: !newItem && state.wagerAccepted,
        );
        if (newItem) _answerId = null;
      case 'match:item':
        final item = MatchItem.fromJson(d);
        state = state.copyWith(item: item, reveal: null, myAnswer: null, answerStatus: null);
        unawaited(mediaReady(item.itemIdx));
      case 'match:answer_count':
        state = state.copyWith(
          answered: (d['answered'] as num?)?.toInt() ?? 0,
          total: (d['total'] as num?)?.toInt() ?? state.total,
        );
      case 'match:buzz_winner':
        state = state.copyWith(buzzWinnerId: d['userId'] as String?);
      case 'match:player_eliminated':
        state = state.copyWith(eliminated: {...state.eliminated, d['userId'] as String? ?? ''});
      case 'match:bingo_card':
        state = state.copyWith(bingo: LiveBingoCard.fromJson(d));
      case 'match:bingo':
        final b = state.bingo;
        if (b != null && d['userId'] == _me) {
          state = state.copyWith(
            // `marked` here is a count; the cells themselves come with the card.
            bingo: b.copyWith(lines: (d['lines'] as num?)?.toInt() ?? b.lines),
          );
        }
      case 'match:player_joined':
        final s = Standing.fromJson(d);
        if (state.standings.every((x) => x.userId != s.userId)) {
          state = state.copyWith(standings: [...state.standings, s], total: state.total + 1);
        }
      case 'match:role_changed':
        if (d['userId'] == _me) state = state.copyWith(spectating: d['role'] == 'SPECTATOR');
      case 'match:reveal':
        final reveal = MatchReveal.fromJson(d);
        final mine = reveal.forUser(_me);
        state = state.copyWith(
          reveal: reveal,
          standings: [
            for (final s in state.standings)
              () {
                final p = reveal.forUser(s.userId);
                return p == null ? s : s.copyWith(score: s.score + p.points, streak: p.streak);
              }(),
          ],
          myAnswerMs: mine?.ms,
        );
      case 'match:leaderboard':
        state = state.copyWith(standings: _standings(d['standings']));
      case 'match:podium':
        final podium = MatchPodium.fromJson(d);
        state = state.copyWith(
          podium: podium,
          standings: podium.standings.isEmpty ? state.standings : podium.standings,
        );
      case 'match:recap':
        state = state.copyWith(recap: d);
      case 'match:host_line':
        state = state.copyWith(hostLine: HostLine.fromJson(d), hostLineSeq: state.hostLineSeq + 1);
    }
  }

  List<Standing> _standings(dynamic raw) => (raw as List<dynamic>? ?? const [])
      .map((e) => Standing.fromJson(e as Map<String, dynamic>))
      .toList();

  /// Sends the answer with a stable `answerId` so a retry is idempotent.
  Future<String?> answer(AnswerPayload payload) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || !state.canAnswer) return null;
    _answerId ??= _uuid.v4();
    final sent = DateTime.now().millisecondsSinceEpoch;
    state = state.copyWith(myAnswer: payload, answerStatus: 'sending');
    final ack = await socket.emitAck('match:answer', {
      'matchId': matchId,
      'itemIdx': state.phase.itemIdx,
      'seq': state.phase.phaseSeq,
      'answerId': _answerId,
      'payload': payload.toJson(),
    });
    switch (ack) {
      case AckOk(:final data):
        final status = data['status'] as String? ?? 'accepted';
        state = state.copyWith(
          answerStatus: status,
          myAnswerMs:
              (data['serverMs'] as num?)?.toInt() ?? (DateTime.now().millisecondsSinceEpoch - sent),
        );
        return status;
      case AckErr(:final code):
        state = state.copyWith(
          answerStatus: code,
          myAnswer: code == 'RATE_LIMITED' ? null : state.myAnswer,
        );
        return code;
    }
  }

  Future<String?> buzz() async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return null;
    final ack = await socket.emitAck('match:buzz', {
      'matchId': matchId,
      'itemIdx': state.phase.itemIdx,
    });
    return ack is AckOk<Map<String, dynamic>>
        ? ack.data['status'] as String?
        : ack.errorOrNull?.code;
  }

  Future<bool> placeWager(int points) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return false;
    final ack = await socket.emitAck('match:wager', {
      'matchId': matchId,
      'itemIdx': state.phase.itemIdx,
      'points': points,
    });
    if (ack is AckOk<Map<String, dynamic>>) {
      state = state.copyWith(
        wager: (ack.data['wager'] as num?)?.toInt() ?? points,
        wagerAccepted: ack.data['accepted'] != false,
      );
      return true;
    }
    return false;
  }

  Future<void> mediaReady(int itemIdx) async {
    await ref.read(gameSocketProvider)?.emitAck('match:media_ready', {
      'matchId': matchId,
      'itemIdx': itemIdx,
    });
  }

  Future<void> resync() async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return;
    final ack = await socket.emitAck('match:resync', {
      'matchId': matchId,
      'lastSeq': socket.seq.lastSeq(matchId),
    });
    if (ack is AckOk<Map<String, dynamic>> && ack.data['snapshot'] is Map<String, dynamic>) {
      applySnapshot(MatchSnapshot.fromWire(ack.data['snapshot'] as Map<String, dynamic>));
    }
  }
}
