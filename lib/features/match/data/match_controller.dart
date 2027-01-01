import 'dart:async';
import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart'
    show AnswerWay, ModeRules, PartyFinaleRule, PartyRule;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/media/picture_cache.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/socket/game_event.dart';
import '../../aflam/domain/aflam_models.dart';
import '../../boards/domain/board_models.dart';
import '../../play/domain/answer_payload.dart';
import '../domain/match_models.dart';
import '../domain/team_play.dart';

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
    @Default(false) bool spectating,
    Map<String, dynamic>? rules,
    @Default(0) int hostLineSeq,

    /// The phase the host line was said in; a screen may drop it afterwards.
    @Default(-1) int hostLinePhaseSeq,
    String? me,
    String? hostUserId,

    /// Party: this item's confidence pick, the values already spent, the
    /// finale vote and bet, and a counter bumped by every host correction.
    int? pick,
    @Default(<int>[]) List<int> picksUsed,
    FinaleState? finale,
    String? myVote,
    int? finaleBet,
    @Default(false) bool finaleBetAccepted,
    @Default(0) int correctionSeq,
    String? lastCorrectedUserId,

    /// Party: the value chosen for the open item and not sent yet.
    int? draftPick,

    /// Party: how each spent value went (true won, false lost). A spent value
    /// with no entry was played in silence, or its answer is not shown yet.
    @Default(<int, bool>{}) Map<int, bool> pickOutcomes,

    /// Table flow: the answers this player may see before the reveal, and who
    /// has answered the open item.
    @Default(<String, PeerAnswer>{}) Map<String, PeerAnswer> peerAnswers,
    @Default(<String>{}) Set<String> answeredIds,

    /// Players who left the room or lost their connection: the game goes on
    /// without waiting for them.
    @Default(<String>{}) Set<String> away,

    /// Players who left the app while the current question was open and before
    /// answering it (`match:left_app`). A scored match takes the question from
    /// them; a party marks them for everyone and lets the host judge.
    @Default(<String>{}) Set<String> leftApp,

    /// The reveal on screen arrived live, not from a snapshot: only then is
    /// there a moment of suspense to play before the answer.
    @Default(false) bool revealFresh,

    /// The resolved level of the match (`match:started` / snapshot).
    String? difficulty,

    /// An Aflam match (no quiz): the turn on stage and what this player may
    /// know of it. Null in every other mode.
    AflamGame? aflam,

    /// A game with no quiz: the board as it stands. Null in every other mode.
    BoardView? board,

    /// A match of two teams that answer together. Null in every other mode.
    TeamPlay? teamPlay,
  }) = _LiveMatchState;

  const LiveMatchState._();

  static final _parsedParty = Expando<PartyRule>('party');

  MatchPhase get phaseKind => phase.kind;

  /// The host had everyone type the answers: a choice question of words shows no choices.
  bool get typedAnswers => AnswerWay.fromWire(rules?['answerWay']) == AnswerWay.typing;

  /// The party rules of the match, or null when it is not a party. Parsed
  /// once per rules map: the screen asks several times on every build.
  PartyRule? get party {
    final r = rules;
    if (r == null || r['party'] is! Map) return null;
    final p = _parsedParty[r] ??= ModeRules.fromJson(r).party;
    return p.enabled ? p : null;
  }

  bool get isParty => party != null;

  bool get isAflam => aflam != null;

  /// A game with no quiz, played on one board.
  bool get isBoard => board != null;

  /// Two teams, each held to the one answer its captain locks.
  bool get isTeams => teamPlay != null;

  /// The side this player is on in a match played in two teams.
  int? get myTeam => spectating ? null : standingOf(me ?? '')?.team;

  /// I lock my side's answer.
  bool get isCaptain => !spectating && (teamPlay?.isCaptain(me) ?? false);

  /// My side has answered the open question.
  bool get myTeamLocked => teamPlay?.locked.contains(myTeam) ?? false;

  /// What I suggested for the open question.
  AnswerPayload? get mySuggestion {
    final mine = teamPlay?.suggestions[me];
    return mine == null ? null : AnswerPayload.fromJson(mine);
  }

  /// Teams: I may still have my say on the open question.
  bool get canSuggest =>
      isTeams &&
      phaseKind == MatchPhase.question &&
      myTeam != null &&
      !myTeamLocked &&
      !lostToLeaving;

  bool get canLock => canSuggest && isCaptain && !teamPlay!.locking;

  /// This player's part in the Aflam turn on stage.
  AflamPart get aflamPart => aflam?.partOf(me: me, myTeam: myTeam) ?? AflamPart.watcher;

  /// The flow where answers are shown to those who sent theirs and every step
  /// after the question waits for the host.
  bool get isTable => party?.isTable ?? false;

  /// Whoever paces a party: every host action keys off this.
  bool get isHost => me != null && me!.isNotEmpty && me == hostUserId;

  /// A host who does not answer. One who inherited the role mid-match is
  /// still a ranked player and keeps answering; only a host outside the
  /// standings is a pure referee.
  bool get isReferee =>
      isParty && isHost && !(party?.hostPlays ?? false) && standingOf(me ?? '') == null;

  /// The finale's bets, the only ones the server takes (`rules.party.finale.bets`, 0, 10
  /// and 20 by default; contracts 0.37.0). Silence on the final question loses the bet too.
  List<int> get finaleStakes => party?.finale.bets ?? PartyFinaleRule.defaultBets;

  /// Answers are closed; in the table flow everyone then sees every answer.
  bool get answersClosed => phaseKind == MatchPhase.locked || phaseKind == MatchPhase.reveal;

  bool get isFinaleItem => item?.finale == true || (isParty && phase.itemIdx >= itemCount);

  /// Picks left to spend, in order (the current pick counts as spent).
  List<int> get remaining => [
    for (var v = 1; v <= itemCount; v++)
      if (!picksUsed.contains(v) && v != pick) v,
  ];

  int get myScore => standingOf(me ?? '')?.score ?? 0;

  /// The most a player may bet on the final question.
  int get finaleMax => finaleStakes.last;

  /// This player left the app during the open question, and it is lost to them.
  bool get lostToLeaving => !isParty && me != null && leftApp.contains(me);

  /// Table flow: the value sent with this item's answer can still be swapped
  /// for another unspent one until the question closes.
  bool get canChangePick =>
      isTable &&
      !isFinaleItem &&
      phaseKind == MatchPhase.question &&
      myAnswer != null &&
      pick != null &&
      (answerStatus == 'accepted' || answerStatus == 'dup') &&
      !spectating &&
      !isReferee;

  bool get canAnswer =>
      phaseKind == MatchPhase.question &&
      myAnswer == null &&
      !spectating &&
      !isReferee &&
      !lostToLeaving;
  int get itemCount => phase.itemCount == 0 ? (started?.itemCount ?? 0) : phase.itemCount;
  int get itemTimeMs => item?.timeLimitMs ?? started?.itemTimeMs ?? 15000;

  DateTime? get endsAt =>
      phase.endsAt == null ? null : DateTime.fromMillisecondsSinceEpoch(phase.endsAt!);

  /// The host stopped the match (`match:end`): everyone goes back to the lobby.
  bool get endedByHost => phaseKind == MatchPhase.aborted && phase.endedBy != null;

  /// The host may still stop the match: it has started and is not at the podium or over.
  bool get canEndGame =>
      isHost && !phaseKind.isOver && phaseKind != MatchPhase.podium && started != null;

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

  /// What the player has typed or chosen on the open item and not sent yet.
  /// A plain field, not state: it changes on every keystroke and nothing
  /// draws it. At the deadline it goes out as the answer ([_sendPending]).
  AnswerPayload? _pending;
  int _pendingItem = -1;
  Timer? _deadlineTimer;
  Timer? _itemTimer;

  /// How long the question may be missing after its phase opened before it is asked for again.
  static const missingItemGrace = Duration(seconds: 1);

  /// The longest a question is held for its pictures.
  static const pictureWait = Duration(seconds: 6);

  /// How long before the question's deadline the unsent answer goes out. The
  /// server takes an answer until 250 ms after the deadline (plus RTT credit),
  /// so this leaves room for the trip.
  static const pendingLeadMs = 150;

  @override
  LiveMatchState build(String matchId) {
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.events.listen(_onEvent);
    ref.onDispose(() {
      _sub?.cancel();
      _deadlineTimer?.cancel();
      _itemTimer?.cancel();
    });
    // `match:started` often goes out before this controller exists (it is
    // built when the match screen opens); a snapshot brings the rules, host
    // and phase in.
    if (socket != null) Future.microtask(_catchUp);
    return LiveMatchState(me: ref.read(authControllerProvider).user?.id);
  }

  String get _me => ref.read(authControllerProvider).user?.id ?? '';

  /// From `room:join` / `match:resync` / `GET /matches/:id`.
  static AnswerPayload? _payloadOf(Map<String, dynamic>? answer) {
    final payload = answer?['payload'];
    return payload is Map<String, dynamic> ? AnswerPayload.fromJson(payload) : null;
  }

  void applySnapshot(MatchSnapshot snap) {
    ref.read(gameSocketProvider)?.seq.reset(matchId, snap.seq ?? snap.phaseSeq);
    final spent = snap.myPicks;
    // The value riding on the open item is the chosen one, not a spent one.
    final open =
        snap.phaseKind == MatchPhase.roundIntro ||
        snap.phaseKind == MatchPhase.question ||
        snap.phaseKind == MatchPhase.locked;
    final riding = spent == null || !open
        ? null
        : spent.where((p) => p.itemIdx == snap.itemIdx).firstOrNull;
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
      reveal: snap.lastReveal ?? snap.reveal ?? state.reveal,
      revealFresh: false,
      standings: snap.standings.isNotEmpty
          ? snap.standings
          : (snap.players.isNotEmpty ? snap.players : state.standings),
      total: snap.total ?? (snap.players.isNotEmpty ? snap.players.length : state.total),
      // Answered before dropping: keep the input locked after the resume.
      myAnswer: _payloadOf(snap.myAnswer) ?? state.myAnswer,
      myAnswerMs: (snap.myAnswer?['serverMs'] as num?)?.toInt() ?? state.myAnswerMs,
      bingo: snap.bingo ?? state.bingo,
      rules: snap.rules.isEmpty ? state.rules : snap.rules,
      hostUserId: snap.hostUserId ?? state.hostUserId,
      picksUsed: spent != null
          ? [
              for (final p in spent)
                if (p != riding) p.pick,
            ]
          : (snap.picksUsed.isNotEmpty ? snap.picksUsed : state.picksUsed),
      pick: riding?.pick ?? state.pick,
      pickOutcomes: spent == null
          ? state.pickOutcomes
          : {
              for (final p in spent)
                if (p.isCorrect != null) p.pick: p.isCorrect!,
            },
      peerAnswers: {for (final a in snap.peerAnswers) a.userId: a},
      answeredIds: snap.answeredIds.toSet(),
      leftApp: snap.leftApp.toSet(),
      finale: snap.finale ?? state.finale,
      myVote: snap.myVote ?? state.myVote,
      difficulty: snap.difficulty ?? state.difficulty,
      aflam: snap.aflam == null ? state.aflam : AflamGame.fromSnapshot(snap.aflam!),
      board: _boardOf(snap) ?? state.board,
      teamPlay: _teamsOf(snap) ?? state.teamPlay,
      // A screen that opens after `match:started` went out learns the match
      // from a snapshot, which names the quiz by id only.
      started:
          state.started ??
          MatchStarted(
            matchId: matchId,
            quiz: snap.quiz ?? {'id': ?snap.quizId, 'itemCount': snap.itemCount},
            mode: snap.mode ?? {'id': ?snap.modeId},
            rules: snap.rules,
            players: snap.players,
            itemTimeMs: snap.itemTimeMs,
            hostUserId: snap.hostUserId,
            difficulty: snap.difficulty,
          ),
    );
    _scoreBoard();
    final wager = snap.myWager;
    if (state.isParty && wager != null && wager > 0) {
      final finaleBet = snap.phaseKind == MatchPhase.finaleWager || snap.itemIdx >= snap.itemCount;
      state = finaleBet
          ? state.copyWith(finaleBet: wager, finaleBetAccepted: true)
          : state.copyWith(pick: wager);
    }
    if (state.isReferee && state.spectating) state = state.copyWith(spectating: false);
    if ((snap.aflam != null || state.isBoard) && snap.players.isNotEmpty) {
      state = state.copyWith(
        spectating: snap.players.every((p) => p.userId != _me || p.role == 'SPECTATOR'),
      );
    }
    if (state.teamPlay case final play?) {
      if (play.rows.isNotEmpty) state = state.copyWith(spectating: play.teamOf(_me) == null);
      _seat(play);
    }
    _armDeadline();
  }

  /// Keeps what the player has on the open item, to send when time runs out
  /// before they do. Null when the box is empty or nothing is chosen.
  void setPending(AnswerPayload? payload) {
    _pending = payload;
    _pendingItem = state.phase.itemIdx;
  }

  /// Schedules [_sendPending] just before the open question's deadline, or
  /// cancels it when no question is open.
  void _armDeadline() {
    _deadlineTimer?.cancel();
    _deadlineTimer = null;
    final endsAt = state.phase.endsAt;
    if (state.phaseKind != MatchPhase.question || endsAt == null) return;
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    final ms = endsAt - offset - DateTime.now().millisecondsSinceEpoch - pendingLeadMs;
    final seq = state.phase.phaseSeq;
    _deadlineTimer = Timer(Duration(milliseconds: math.max(0, ms)), () => _sendPending(seq));
  }

  /// A question whose `match:item` never came (it went out while this device was joining) would
  /// be an empty screen to the end of its time: a snapshot brings it.
  void _expectItem() {
    _itemTimer?.cancel();
    _itemTimer = null;
    if (state.phaseKind != MatchPhase.question || state.isAflam) return;
    final itemIdx = state.phase.itemIdx;
    _itemTimer = Timer(missingItemGrace, () {
      if (state.phase.itemIdx == itemIdx && state.item?.itemIdx != itemIdx) unawaited(resync());
    });
  }

  /// Time is up and the player has not sent: what they typed or chose counts
  /// as their answer. A party sends the chosen value, or else the lowest one
  /// still free, which is what the server would spend on a silent player.
  Future<void> _sendPending(int phaseSeq) async {
    final payload = _pending;
    if (payload == null || _pendingItem != state.phase.itemIdx) return;
    if (state.isTeams) {
      // What a member has not sent is still their say; the server sends what
      // most of the side suggested when nobody locks.
      if (state.phase.phaseSeq == phaseSeq) await suggest(payload);
      return;
    }
    if (state.phase.phaseSeq != phaseSeq || !state.canAnswer) return;
    final buzzer = state.rules?['buzzer'];
    if (buzzer is Map && buzzer['enabled'] == true && state.buzzWinnerId != _me) return;
    int? wager;
    if (state.isParty && !state.isFinaleItem) {
      wager = state.draftPick ?? state.remaining.firstOrNull;
    }
    await answer(payload, wager: wager);
  }

  void _onEvent(GameEvent e) {
    if (e is RoomEvent) {
      // A socket sits in one room, so this is the room the match plays in.
      switch (e.name) {
        case 'room:host_changed':
          final host = e.data['hostUserId'] as String?;
          if (host != null && state.hostUserId != null && !state.phaseKind.isOver) {
            state = state.copyWith(hostUserId: host);
          }
        case 'room:player_left' || 'room:presence':
          final id = e.data['userId'] as String?;
          if (id != null) _setAway(id, away: e.data['connected'] != true);
        case 'room:player_joined':
          final player = e.data['player'];
          if (player is Map && player['userId'] is String) {
            _setAway(player['userId'] as String, away: false);
          }
      }
      return;
    }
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
          hostUserId: started.hostUserId ?? state.hostUserId,
          difficulty: started.difficulty ?? state.difficulty,
          picksUsed: const [],
          pickOutcomes: const {},
          draftPick: null,
          peerAnswers: const {},
          answeredIds: const {},
          finale: null,
          myVote: null,
          finaleBet: null,
          finaleBetAccepted: false,
          aflam: _isAflam(started.rules) ? AflamGame.started(_block(d['aflam'])) : null,
          board: BoardView.ofRules(started.rules),
          teamPlay: _isTeams(started.rules) ? TeamPlay(rows: TeamPlay.rowsOf(d['teams'])) : null,
        );
        state = state.copyWith(
          spectating: !state.isReferee && started.players.every((p) => p.userId != _me),
        );
        if (state.teamPlay case final play?) _seat(play);
      case 'match:phase':
        final phase = PhaseInfo.fromJson(d);
        final newItem = phase.itemIdx != state.phase.itemIdx;
        // The podium's line is the game's last word: it stays once the match ends.
        final lastWord =
            state.phaseKind == MatchPhase.podium && state.hostLinePhaseSeq == state.phase.phaseSeq;
        state = state.copyWith(
          phase: phase,
          hostLinePhaseSeq: lastWord ? phase.phaseSeq : state.hostLinePhaseSeq,
          myAnswer: newItem ? null : state.myAnswer,
          answerStatus: newItem ? null : state.answerStatus,
          myAnswerMs: newItem ? null : state.myAnswerMs,
          reveal: newItem ? null : state.reveal,
          revealFresh: !newItem && state.revealFresh,
          buzzWinnerId: newItem ? null : state.buzzWinnerId,
          answered: newItem ? 0 : state.answered,
          wager: newItem ? null : state.wager,
          wagerAccepted: !newItem && state.wagerAccepted,
          pick: newItem ? null : state.pick,
          draftPick: newItem ? null : state.draftPick,
          peerAnswers: newItem ? const {} : state.peerAnswers,
          answeredIds: newItem ? const {} : state.answeredIds,
          leftApp: newItem ? const {} : state.leftApp,
          picksUsed: newItem && state.pick != null && !state.picksUsed.contains(state.pick)
              ? [...state.picksUsed, state.pick!]
              : state.picksUsed,
          aflam: _aflamPhase(phase, _block(d['aflam'])),
          board: state.board?.onPhase(
            _block(d['board']),
            ended: phase.kind != MatchPhase.boardPlay,
          ),
          teamPlay: newItem ? state.teamPlay?.onItem() : state.teamPlay,
        );
        if (newItem) {
          _answerId = null;
          _pending = null;
        }
        _scoreBoard();
        _armDeadline();
        _expectItem();
      case 'match:board_move':
        state = state.copyWith(board: state.board?.onMove(d));
        _scoreBoard();
      case 'match:drawn':
        state = state.copyWith(board: state.board?.onDrawn(d));
      case 'match:draw_word':
        state = state.copyWith(board: state.board?.onWord(d));
        if (d['kind'] == 'miss' && d['userId'] == _me) _freeze(d['freezeMs']);
      case 'match:item':
        final item = MatchItem.fromJson(d);
        state = state.copyWith(item: item, reveal: null, myAnswer: null, answerStatus: null);
        unawaited(_readyFor(item));
      case 'match:answer_count':
        final who = d['userId'];
        state = state.copyWith(
          answered: (d['answered'] as num?)?.toInt() ?? 0,
          total: (d['total'] as num?)?.toInt() ?? state.total,
          answeredIds: who is String && _isOpenItem(d)
              ? {...state.answeredIds, who}
              : state.answeredIds,
        );
      case 'match:peer_answer':
        if (!_isOpenItem(d)) return;
        final a = PeerAnswer.fromJson(d);
        state = state.copyWith(
          peerAnswers: {...state.peerAnswers, a.userId: a},
          answeredIds: {...state.answeredIds, a.userId},
        );
      case 'match:answers':
        if (!_isOpenItem(d)) return;
        final rows = [
          for (final r in d['answers'] as List<dynamic>? ?? const [])
            PeerAnswer.fromJson(r as Map<String, dynamic>),
        ];
        state = state.copyWith(
          peerAnswers: {for (final a in rows) a.userId: a},
          answeredIds: {
            for (final a in rows)
              if (a.payload != null) a.userId,
          },
          answered: (d['answered'] as num?)?.toInt() ?? state.answered,
          total: (d['total'] as num?)?.toInt() ?? state.total,
        );
      case 'match:buzz_winner':
        state = state.copyWith(buzzWinnerId: d['userId'] as String?);
      case 'match:buzz_released':
        // Only the player named lost the buzz; a newer winner keeps it.
        if (_isOpenItem(d) && state.buzzWinnerId == d['lockedOutUserId']) {
          state = state.copyWith(buzzWinnerId: null);
        }
      case 'match:left_app':
        final who = d['userId'];
        if (who is String && _isOpenItem(d) && !state.leftApp.contains(who)) {
          state = state.copyWith(leftApp: {...state.leftApp, who});
          if (who == _me) _dropMySuggestion();
        }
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
          state = state.copyWith(
            standings: [...state.standings, s],
            // A Teams match counts the sides that answered, not the players.
            total: state.isTeams ? state.total : state.total + 1,
          );
        }
      case 'match:role_changed':
        if (d['userId'] == _me) state = state.copyWith(spectating: d['role'] == 'SPECTATOR');
        // A promoted spectator is seated on a side: the snapshot has it and the part.
        if (state.isAflam || state.isTeams) unawaited(resync());
      case 'match:teams':
        _onTeams(d['teams'], open: _itemOpen);
      case 'match:team_suggestion':
        final who = d['userId'];
        if (who is String && _isOpenItem(d)) {
          state = state.copyWith(teamPlay: state.teamPlay?.onSuggestion(who, _block(d['payload'])));
        }
      case 'match:team_locked':
        final team = (d['team'] as num?)?.toInt();
        if (team != null && _isOpenItem(d)) {
          state = state.copyWith(teamPlay: state.teamPlay?.onLocked(team));
        }
      case 'match:team_answer':
        final team = (d['team'] as num?)?.toInt();
        if (team != null && _isOpenItem(d)) {
          state = state.copyWith(
            teamPlay: state.teamPlay?.onAnswer(team: team, answer: TeamAnswer.fromJson(d)),
          );
        }
      case 'match:aflam_suggestions':
        state = state.copyWith(aflam: state.aflam?.onSuggestions(d));
      case 'match:aflam_secret':
        state = state.copyWith(aflam: state.aflam?.onSecret(d));
      case 'match:aflam_guessed':
        state = state.copyWith(aflam: state.aflam?.onGuessed(d));
      case 'match:reveal' when state.isTeams:
        final reveal = MatchReveal.fromJson(d);
        final play = state.teamPlay!.onReveal(reveal.perTeam);
        state = state.copyWith(reveal: reveal, revealFresh: true, teamPlay: play);
        _seat(play);
      case 'match:reveal':
        final reveal = MatchReveal.fromJson(d);
        final mine = reveal.forUser(_me);
        final stake = mine?.wager;
        state = state.copyWith(
          reveal: reveal,
          revealFresh: true,
          // The table flow's totals come with the scores that follow every
          // item; adding the reveal on top would count an answer twice after
          // a resync, since the server scores it when it is sent.
          standings: state.isTable
              ? state.standings
              : [
                  for (final s in state.standings)
                    () {
                      final p = reveal.forUser(s.userId);
                      return p == null
                          ? s
                          : s.copyWith(score: s.score + p.points, streak: p.streak);
                    }(),
                ],
          draftPick: null,
          pickOutcomes:
              state.isParty &&
                  !state.isFinaleItem &&
                  mine?.payload != null &&
                  stake != null &&
                  stake > 0
              ? {...state.pickOutcomes, stake: mine!.isCorrect}
              : state.pickOutcomes,
          myAnswerMs: mine?.ms,
          picksUsed:
              state.isParty &&
                  !state.isFinaleItem &&
                  mine?.wager != null &&
                  mine!.wager! > 0 &&
                  !state.picksUsed.contains(mine.wager)
              ? [...state.picksUsed, mine.wager!]
              : state.picksUsed,
          pick: state.isParty && !state.isFinaleItem && mine?.wager != null ? null : state.pick,
        );
      case 'match:answer_corrected':
        final c = e as AnswerCorrectedEvent;
        final reveal = state.reveal;
        final myStake = c.userId == _me && reveal?.itemIdx == c.itemIdx && !state.isFinaleItem
            ? reveal?.forUser(_me)?.wager
            : null;
        state = state.copyWith(
          pickOutcomes: myStake != null && myStake > 0
              ? {...state.pickOutcomes, myStake: c.isCorrect}
              : state.pickOutcomes,
          reveal: reveal == null || reveal.itemIdx != c.itemIdx
              ? reveal
              : reveal.copyWith(
                  perPlayer: [
                    for (final p in reveal.perPlayer)
                      p.userId == c.userId
                          ? p.copyWith(isCorrect: c.isCorrect, points: c.points)
                          : p,
                  ],
                ),
          standings: [
            for (final s in state.standings) s.userId == c.userId ? s.copyWith(score: c.score) : s,
          ],
          correctionSeq: state.correctionSeq + 1,
          lastCorrectedUserId: c.userId,
        );
      case 'match:finale_vote':
        final v = e as FinaleVoteEvent;
        final f = state.finale ?? const FinaleState();
        final voter = d['userId'];
        final choice = d['difficulty'];
        // An empty tally opens a vote round: whatever an earlier one left is void.
        final fresh = v.voted == 0;
        state = state.copyWith(
          finale: f.copyWith(
            tally: v.tally,
            voted: v.voted,
            total: v.total,
            votes: fresh
                ? const {}
                : (voter is String && choice is String ? {...f.votes, voter: choice} : f.votes),
            wagered: fresh ? 0 : f.wagered,
            wagers: fresh ? null : f.wagers,
          ),
          myVote: fresh ? null : state.myVote,
          finaleBet: fresh ? null : state.finaleBet,
          finaleBetAccepted: !fresh && state.finaleBetAccepted,
        );
      case 'match:finale':
        final f = e as FinaleEvent;
        state = state.copyWith(
          finale: (state.finale ?? const FinaleState()).copyWith(
            difficulty: f.difficulty,
            tally: f.tally.isEmpty ? (state.finale?.tally ?? const {}) : f.tally,
          ),
        );
      case 'match:finale_wagers':
        final f = state.finale ?? const FinaleState();
        final rows = d['wagers'];
        state = state.copyWith(
          finale: f.copyWith(
            wagered: (d['wagered'] as num?)?.toInt() ?? f.wagered,
            total: (d['total'] as num?)?.toInt() ?? f.total,
            wagers: rows is List<dynamic>
                ? [for (final r in rows) FinaleWager.fromJson(r as Map<String, dynamic>)]
                : f.wagers,
          ),
        );
      case 'match:leaderboard':
        state = state.copyWith(standings: _standings(d['standings']));
        _onTeams(d['teams']);
      case 'match:podium':
        final podium = MatchPodium.fromJson(d);
        state = state.copyWith(
          podium: podium,
          standings: podium.standings.isEmpty ? state.standings : podium.standings,
          aflam: state.aflam?.onPodium(_block(d['aflam'])),
        );
        _onTeams(d['teams']);
      case 'match:recap':
        state = state.copyWith(recap: d);
      case 'match:host_line':
        state = state.copyWith(
          hostLine: HostLine.fromJson(d),
          hostLineSeq: state.hostLineSeq + 1,
          hostLinePhaseSeq: state.phase.phaseSeq,
        );
    }
  }

  static bool _isAflam(Map<String, dynamic> rules) {
    final rule = rules['aflam'];
    return rule is Map && rule['enabled'] == true;
  }

  static bool _isTeams(Map<String, dynamic> rules) =>
      rules['team'] is Map && ModeRules.fromJson(rules).isTeamPlay;

  /// The open item's points are not shown yet, though a table may have them.
  bool get _itemOpen =>
      state.phaseKind == MatchPhase.question ||
      state.phaseKind == MatchPhase.locked ||
      (state.phaseKind == MatchPhase.reveal && state.reveal == null);

  /// A snapshot's Teams match. The server scores a side as it locks, so a
  /// table read while a question is open has those points already.
  static TeamPlay? _teamsOf(MatchSnapshot snap) {
    if (!_isTeams(snap.rules)) return null;
    final locked = snap.teamsLocked.toSet();
    return TeamPlay(
      rows: TeamPlay.rowsOf(snap.teams),
      locked: locked,
      counted: snap.phaseKind == MatchPhase.reveal ? teamSides.toSet() : locked,
      suggestions: {for (final s in snap.teamSuggestions) s.userId: ?s.payload},
      answer: snap.teamAnswer,
    );
  }

  /// A table of the two sides came: whoever moved, joined or took the armband.
  void _onTeams(Object? raw, {bool open = false}) {
    final play = state.teamPlay?.onTable(raw, open: open);
    if (play == null) return;
    state = state.copyWith(teamPlay: play);
    _seat(play);
  }

  /// The players carry their side's number and score: nobody scores alone.
  void _seat(TeamPlay play) {
    state = state.copyWith(
      standings: [
        for (final s in state.standings)
          switch (play.row(play.teamOf(s.userId))) {
            final TeamRow r => s.copyWith(
              team: r.team,
              score: r.score,
              rank: r.rank,
              streak: r.streak,
            ),
            null => s,
          },
      ],
    );
  }

  /// Leaving the app costs a member their say: the server took it back.
  void _dropMySuggestion() {
    if (state.myTeamLocked) return;
    state = state.copyWith(teamPlay: state.teamPlay?.onSuggestion(_me, null));
  }

  static Map<String, dynamic>? _block(Object? raw) => switch (raw) {
    final Map<String, dynamic> m => m,
    final Map<dynamic, dynamic> m => Map<String, dynamic>.from(m),
    _ => null,
  };

  /// The game after [phase]. A controller built after `match:started` went
  /// out learns it is an Aflam match from the first phase that carries a turn.
  AflamGame? _aflamPhase(PhaseInfo phase, Map<String, dynamic>? block) {
    final game = state.aflam ?? (block == null ? null : const AflamGame());
    return game?.onPhase(phase.phase, block);
  }

  /// A snapshot's game with no quiz. The wait after a wrong tap goes on through a dropped
  /// connection.
  BoardView? _boardOf(MatchSnapshot snap) {
    final board = BoardView.ofRules(snap.rules)
        ?.onPhase(snap.board, ended: snap.phaseKind != MatchPhase.boardPlay);
    if (board == null || snap.myFreezeMs <= 0) return board;
    return board.copyWith(frozenUntil: DateTime.now().add(Duration(milliseconds: snap.myFreezeMs)));
  }

  /// The players' points are the board's: they change with a move, before any table is sent.
  void _scoreBoard() {
    final scores = state.board?.scores;
    if (scores == null || state.podium != null) return;
    state = state.copyWith(
      standings: [for (final s in state.standings) s.copyWith(score: scores[s.userId] ?? 0)],
    );
  }

  void _freeze(Object? ms) {
    if (ms is! num || ms <= 0) return;
    state = state.copyWith(
      board: state.board?.copyWith(
        frozenUntil: DateTime.now().add(Duration(milliseconds: ms.toInt())),
      ),
    );
  }

  void _setAway(String userId, {required bool away}) {
    if (state.away.contains(userId) == away) return;
    state = state.copyWith(
      away: away ? {...state.away, userId} : ({...state.away}..remove(userId)),
    );
  }

  List<Standing> _standings(dynamic raw) => (raw as List<dynamic>? ?? const [])
      .map((e) => Standing.fromJson(e as Map<String, dynamic>))
      .toList();

  bool _isOpenItem(Map<String, dynamic> d) =>
      (d['itemIdx'] as num?)?.toInt() == state.phase.itemIdx;

  /// The values spent, read from an ack's `remaining` (the value [riding] on
  /// the open item is shown as chosen, not as spent).
  List<int>? _spentFrom(dynamic remaining, int? riding) {
    if (remaining is! List<dynamic>) return null;
    final left = remaining.map((e) => (e as num).toInt()).toSet();
    return [
      for (var v = 1; v <= state.itemCount; v++)
        if (!left.contains(v) && v != riding) v,
    ];
  }

  /// Party: chooses or changes the value for the open item. It goes out with
  /// the answer, so until then nothing is spent.
  void choosePick(int value) {
    if (!state.canAnswer || state.isFinaleItem) return;
    if (value < 1 || value > state.itemCount || state.picksUsed.contains(value)) return;
    state = state.copyWith(draftPick: value, answerStatus: null);
  }

  /// Table flow: swaps the value riding on the answer already sent. Shown at
  /// once and taken back if the server refuses it.
  Future<bool> changePick(int value) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || !state.canChangePick) return false;
    final before = state.pick;
    if (value == before) return true;
    if (value < 1 || value > state.itemCount || state.picksUsed.contains(value)) return false;
    final itemIdx = state.phase.itemIdx;
    state = state.copyWith(pick: value);
    final ack = await socket.emitAck('match:wager', {
      'matchId': matchId,
      'itemIdx': itemIdx,
      'points': value,
    });
    if (state.phase.itemIdx != itemIdx) return false;
    if (ack case AckOk(:final data) when data['accepted'] != false) {
      final stake = (data['wager'] as num?)?.toInt() ?? value;
      state = state.copyWith(
        pick: stake,
        picksUsed: _spentFrom(data['remaining'], stake) ?? state.picksUsed,
      );
      return true;
    }
    if (state.pick == value) state = state.copyWith(pick: before);
    return false;
  }

  /// Sends the answer with a stable `answerId` so a retry is idempotent. In a
  /// party [wager] is the value played on a main item, sent in the same emit.
  Future<String?> answer(AnswerPayload payload, {int? wager}) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || !state.canAnswer) return null;
    _answerId ??= _uuid.v4();
    final sent = DateTime.now().millisecondsSinceEpoch;
    final itemIdx = state.phase.itemIdx;
    state = state.copyWith(myAnswer: payload, answerStatus: 'sending');
    final ack = await socket.emitAck('match:answer', {
      'matchId': matchId,
      'itemIdx': itemIdx,
      'seq': state.phase.phaseSeq,
      'answerId': _answerId,
      'payload': payload.toJson(),
      'wager': ?wager,
    });
    // The item moved on while the answer was in flight: its ack describes the past.
    if (state.phase.itemIdx != itemIdx) return ack.errorOrNull?.code ?? 'late';
    switch (ack) {
      case AckOk(:final data):
        final status = data['status'] as String? ?? 'accepted';
        if (status == 'bad_wager') {
          // Nothing was stored: the player picks another value and sends again.
          state = state.copyWith(
            myAnswer: null,
            answerStatus: status,
            draftPick: null,
            picksUsed: _spentFrom(data['remaining'], null) ?? state.picksUsed,
          );
          return status;
        }
        final stake = (data['wager'] as num?)?.toInt() ?? wager;
        final main = state.isParty && !state.isFinaleItem;
        final peers = data['peers'];
        state = state.copyWith(
          answerStatus: status,
          myAnswerMs:
              (data['serverMs'] as num?)?.toInt() ?? (DateTime.now().millisecondsSinceEpoch - sent),
          draftPick: null,
          pick: main ? (stake ?? state.pick) : state.pick,
          picksUsed: main
              ? (_spentFrom(data['remaining'], stake) ?? state.picksUsed)
              : state.picksUsed,
          peerAnswers: peers is List<dynamic>
              ? {
                  ...state.peerAnswers,
                  for (final p in peers.map((p) => PeerAnswer.fromJson(p as Map<String, dynamic>)))
                    p.userId: p,
                }
              : state.peerAnswers,
          answeredIds: state.isTable ? {...state.answeredIds, _me} : state.answeredIds,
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

  /// Teams: shows my side what I would answer, in place of what I showed
  /// before. Drawn at once and taken back if the server refuses it.
  Future<String?> suggest(AnswerPayload payload) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || !state.canSuggest) return null;
    final before = state.teamPlay?.suggestions[_me];
    final mine = payload.toJson();
    if (const DeepCollectionEquality().equals(before, mine)) return 'accepted';
    final itemIdx = state.phase.itemIdx;
    state = state.copyWith(teamPlay: state.teamPlay?.onSuggestion(_me, mine));
    final ack = await socket.emitAck('match:suggest', {
      'matchId': matchId,
      'itemIdx': itemIdx,
      'seq': state.phase.phaseSeq,
      'payload': mine,
    });
    if (!ref.mounted) return null;
    final status = switch (ack) {
      AckOk(:final data) => data['status'] as String? ?? 'accepted',
      AckErr(:final code) => code,
    };
    if (status != 'accepted' &&
        state.phase.itemIdx == itemIdx &&
        identical(state.teamPlay?.suggestions[_me], mine)) {
      state = state.copyWith(teamPlay: state.teamPlay?.onSuggestion(_me, before));
    }
    return status;
  }

  /// Teams, the captain: locks the side's one answer. It is final.
  Future<String?> lockTeam(AnswerPayload payload) async {
    final socket = ref.read(gameSocketProvider);
    final team = state.myTeam;
    if (socket == null || team == null || !state.canLock) return null;
    _answerId ??= _uuid.v4();
    final itemIdx = state.phase.itemIdx;
    final sent = payload.toJson();
    state = state.copyWith(teamPlay: state.teamPlay?.copyWith(locking: true));
    final ack = await socket.emitAck('match:answer', {
      'matchId': matchId,
      'itemIdx': itemIdx,
      'seq': state.phase.phaseSeq,
      'answerId': _answerId,
      'payload': sent,
    });
    if (!ref.mounted) return null;
    final status = switch (ack) {
      AckOk(:final data) => data['status'] as String? ?? 'accepted',
      AckErr(:final code) => code,
    };
    if (state.phase.itemIdx != itemIdx) return status;
    state = state.copyWith(
      teamPlay: status == 'accepted'
          ? state.teamPlay?.onAnswer(
              team: team,
              answer: TeamAnswer(byUserId: _me, payload: sent),
            )
          : state.teamPlay?.copyWith(locking: false),
    );
    // The side had answered already, or somebody else wears the armband now.
    if (status == 'dup' || status == 'not_captain') unawaited(resync());
    return status;
  }

  /// Tells the server the app went to the background ([focused] false) or came
  /// back after [awayMs]. True when the server holds that this player left the
  /// app during the open question.
  Future<bool> appFocus({required bool focused, int awayMs = 0}) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || state.phaseKind.isOver || state.spectating || state.isReferee) {
      return false;
    }
    final itemIdx = state.phase.itemIdx;
    final ack = await socket.emitAck('match:focus', {
      'matchId': matchId,
      'focused': focused,
      if (focused) 'awayMs': awayMs,
    });
    if (ack case AckOk(:final data) when data['leftApp'] == true) {
      if (state.phase.itemIdx == itemIdx && !state.leftApp.contains(_me)) {
        state = state.copyWith(leftApp: {...state.leftApp, _me});
        _dropMySuggestion();
      }
      return true;
    }
    return false;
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

  /// Party finale: the bet placed during FINALE_WAGER.
  Future<bool> finaleWager(int points) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || state.phaseKind != MatchPhase.finaleWager || state.isReferee) {
      return false;
    }
    // Once the bets are on the table they are closed.
    if (state.finale?.wagers != null) return false;
    final ack = await socket.emitAck('match:wager', {
      'matchId': matchId,
      'itemIdx': state.phase.itemIdx,
      'points': points,
    });
    if (ack is AckOk<Map<String, dynamic>> && ack.data['accepted'] != false) {
      state = state.copyWith(
        finaleBet: (ack.data['wager'] as num?)?.toInt() ?? points,
        finaleBetAccepted: true,
      );
      return true;
    }
    return false;
  }

  Future<bool> vote(String difficulty) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null || state.phaseKind != MatchPhase.finaleVote || state.isReferee) {
      return false;
    }
    final previous = state.myVote;
    state = state.copyWith(myVote: difficulty);
    final ack = await socket.emitAck('match:vote', {'matchId': matchId, 'difficulty': difficulty});
    final ok = ack is AckOk<Map<String, dynamic>> && ack.data['accepted'] != false;
    if (!ok) state = state.copyWith(myVote: previous);
    return ok;
  }

  /// Host: flips one player's verdict on the revealed item.
  Future<AckErr<Map<String, dynamic>>?> overrideVerdict(String userId, bool isCorrect) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final itemIdx = state.reveal?.itemIdx ?? state.phase.itemIdx;
    final ack = await socket.emitAck('match:override', {
      'matchId': matchId,
      'itemIdx': itemIdx,
      'userId': userId,
      'isCorrect': isCorrect,
    });
    if (ack case AckOk(:final data)) {
      _onEvent(
        AnswerCorrectedEvent('match:answer_corrected', {
          'matchId': matchId,
          'itemIdx': itemIdx,
          'userId': userId,
          'isCorrect': isCorrect,
          'points': data['points'],
          'score': data['score'],
          'byUserId': _me,
        }),
      );
      return null;
    }
    return ack.errorOrNull;
  }

  /// Host: closes answers, shows the answer, ends the review, or skips the
  /// vote or bet timer. The phase the button belonged to goes along, so a
  /// second tap that lands after it moved on does nothing.
  Future<AckErr<Map<String, dynamic>>?> next() async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('match:next', {
      'matchId': matchId,
      'phaseSeq': state.phase.phaseSeq,
    });
    return ack.errorOrNull;
  }

  /// Host: stops the match for everyone; the room goes back to its lobby
  /// (`match:end`, contracts 0.26.0). The screens close on the ABORTED that follows.
  Future<AckErr<Map<String, dynamic>>?> endGame() async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('match:end', {'matchId': matchId});
    return ack.errorOrNull;
  }

  /// One Aflam emit for the turn on stage; the ack's `status`, or the error
  /// code. A `late` status means the phase moved on: the screen follows it.
  Future<Map<String, dynamic>> _aflamEmit(String event, [Map<String, dynamic>? extra]) async {
    final socket = ref.read(gameSocketProvider);
    final turnIdx = state.aflam?.turnIdx ?? -1;
    if (socket == null || turnIdx < 0) return const {'status': 'NOT_CONNECTED'};
    final ack = await socket.emitAck(event, {'matchId': matchId, 'turnIdx': turnIdx, ...?extra});
    return switch (ack) {
      AckOk(:final data) => data,
      AckErr(:final code, :final message) => {'status': code, 'message': message},
    };
  }

  /// A player of the side that names the title asks for six others.
  Future<String> aflamSuggest() async {
    final turnIdx = state.aflam?.turnIdx;
    final data = await _aflamEmit('match:aflam_suggest');
    final status = data['status'] as String? ?? 'ok';
    if (status == 'ok' && state.aflam?.turnIdx == turnIdx) {
      state = state.copyWith(aflam: state.aflam?.onSuggestions(data));
    }
    return status;
  }

  /// Names the title: one of those on offer ([titleId]) or the side's own
  /// ([title]). `refused` comes with why (`length`, `policy`, `unknown_title`).
  Future<({String status, String? reason})> aflamPick({
    String? titleId,
    String? title,
    String? kind,
    String? origin,
  }) async {
    final data = await _aflamEmit('match:aflam_pick', {
      'titleId': ?titleId,
      'title': ?title,
      if (title != null) 'kind': ?kind,
      if (title != null) 'origin': ?origin,
    });
    return (status: data['status'] as String? ?? 'picked', reason: data['reason'] as String?);
  }

  /// A teammate of the actor types the title. `correct` ends the turn.
  Future<({String status, String? reason})> aflamGuess(String text) async {
    final data = await _aflamEmit('match:aflam_guess', {'text': text});
    return (status: data['status'] as String? ?? 'wrong', reason: data['reason'] as String?);
  }

  /// The actor: my side said it aloud.
  Future<String> aflamCorrect({String? userId}) async =>
      (await _aflamEmit('match:aflam_correct', {'userId': ?userId}))['status'] as String? ?? 'ok';

  /// The actor gives the turn up for no point.
  Future<String> aflamPass() async =>
      (await _aflamEmit('match:aflam_pass'))['status'] as String? ?? 'ok';

  /// Host, while the result shows: the turn was counted wrong.
  Future<String> aflamOverride({required bool guessed}) async =>
      (await _aflamEmit('match:aflam_override', {'guessed': guessed}))['status'] as String? ?? 'ok';

  /// A move on the board of a game with no quiz: the picture tapped (`symbol`), the place on
  /// the photo (`x`, `y`), the card turned over (`card`), or a guess at the drawing (`text`). What it came to, or the error code.
  Future<String> boardMove(Map<String, dynamic> move) async {
    final socket = ref.read(gameSocketProvider);
    final round = state.board?.round ?? -1;
    if (socket == null || round < 0) return 'NOT_CONNECTED';
    final ack = await socket.emitAck('match:board_move', {
      'matchId': matchId,
      'round': round,
      ...move,
    });
    if (!ref.mounted) return 'late';
    switch (ack) {
      case AckOk(:final data):
        if (data['status'] == 'wrong' || data['status'] == 'frozen') _freeze(data['freezeMs']);
        return data['status'] as String? ?? 'late';
      case AckErr(:final code):
        return code;
    }
  }

  /// One op of the drawing this player makes ([InkSender]): `ok`, `full` when the sheet holds
  /// no more until it is wiped, `late` or `not_your_turn`, or null when it never got there.
  Future<String?> drawInk(int round, Map<String, dynamic> op) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return null;
    final ack = await socket.emitAck('match:draw', {'matchId': matchId, 'round': round, ...op});
    return switch (ack) {
      AckOk(:final data) => data['status'] as String? ?? 'late',
      AckErr(:final code) => code == 'BAD_REQUEST' ? 'late' : null,
    };
  }

  /// The player who draws asks for another word (`change`), or they or the host end the turn
  /// (`skip`).
  Future<String> drawTurn(String action) async {
    final socket = ref.read(gameSocketProvider);
    final round = state.board?.round ?? -1;
    if (socket == null || round < 0) return 'NOT_CONNECTED';
    final ack = await socket.emitAck('match:draw_turn', {
      'matchId': matchId,
      'round': round,
      'action': action,
    });
    return switch (ack) {
      AckOk(:final data) => data['status'] as String? ?? 'late',
      AckErr(:final code) => code,
    };
  }

  /// Tells the server this player can see the question: once its pictures are on the device, or
  /// after [pictureWait] for one that does not come (the server waits 8 s at most).
  Future<void> _readyFor(MatchItem item) async {
    final pictures = item.questionPictures;
    if (pictures.isNotEmpty) {
      await ref.read(pictureCacheProvider).warm(pictures).timeout(pictureWait, onTimeout: () {});
      if (!ref.mounted || state.item?.itemIdx != item.itemIdx) return;
    }
    await mediaReady(item.itemIdx);
  }

  Future<void> mediaReady(int itemIdx) async {
    await ref.read(gameSocketProvider)?.emitAck('match:media_ready', {
      'matchId': matchId,
      'itemIdx': itemIdx,
    });
  }

  Future<void> _catchUp() async {
    if (!ref.mounted || state.started != null || state.rules != null) return;
    await resync();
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
