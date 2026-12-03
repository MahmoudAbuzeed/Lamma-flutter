import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show Difficulty;

/// A party around a table: the host plays and judges, six friends.
const partyRules = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
};

const partyPlayers = [
  Standing(userId: 'u1', name: 'منى', score: 18),
  Standing(userId: 'u2', name: 'عمر', score: 15),
  Standing(userId: 'u3', name: 'سلمى', score: 11),
  Standing(userId: 'u4', name: 'يوسف', score: 9),
  Standing(userId: 'u5', name: 'هنا', score: 6),
  Standing(userId: 'u6', name: 'كريم', score: 4),
];

const _prompt = '«أحلى من الشرف مفيش»، مين صاحب الإفيه ده؟';
const _right = 'توفيق الدقن';

MatchItem partyItem(int idx, {bool finale = false}) => MatchItem(
  itemIdx: idx,
  timeLimitMs: 30000,
  finale: finale,
  difficulty: finale ? 'HARD' : null,
  item: QuizItem(
    id: 'i$idx',
    difficulty: Difficulty.medium,
    prompt: const ItemPrompt(kind: PromptKind.text, text: _prompt),
    input: const ItemInput(kind: InputKind.typed),
  ),
);

const partyPeers = {
  'u1': PeerAnswer(userId: 'u1', payload: {'text': _right}, wager: 5),
  'u2': PeerAnswer(userId: 'u2', payload: {'text': _right}, wager: 3),
  'u3': PeerAnswer(userId: 'u3', payload: {'text': 'عادل أدهم'}, wager: 2),
  'u4': PeerAnswer(userId: 'u4', payload: {'text': 'توفيق الدقن'}, wager: 4),
  'u5': PeerAnswer(userId: 'u5', payload: {'text': 'محمود المليجي'}, wager: 1),
  'u6': PeerAnswer(userId: 'u6'),
};

const partyReveal = MatchReveal(
  itemIdx: 3,
  correct: Reveal(text: _right),
  explanation: 'الإفيه من فيلم «سر طاقية الإخفا» سنة 1959.',
  perPlayer: [
    PlayerReveal(userId: 'u1', payload: {'text': _right}, isCorrect: true, points: 5, wager: 5),
    PlayerReveal(userId: 'u2', payload: {'text': _right}, isCorrect: true, points: 3, wager: 3),
    PlayerReveal(userId: 'u3', payload: {'text': 'عادل أدهم'}, wager: 2),
    PlayerReveal(userId: 'u4', payload: {'text': _right}, isCorrect: true, points: 4, wager: 4),
    PlayerReveal(userId: 'u5', payload: {'text': 'محمود المليجي'}, wager: 1),
    PlayerReveal(userId: 'u6'),
  ],
);

const partyPodium = MatchPodium(
  standings: partyPlayers,
  awards: [
    MatchAward(key: 'sharpshooter', userId: 'u1', name: 'منى', value: 86),
    MatchAward(key: 'fastest', userId: 'u2', name: 'عمر', value: 3200),
  ],
  xp: {'u1': 60},
);

/// The host's screen at [phase] of the third question.
LiveMatchState partyState(
  String phase, {
  int itemIdx = 3,
  bool closed = false,
  MatchReveal? reveal,
  FinaleState? finale,
  MatchPodium? podium,
}) {
  final inItem = const {'ROUND_INTRO', 'QUESTION', 'LOCKED', 'REVEAL'}.contains(phase);
  return LiveMatchState(
    me: 'u1',
    hostUserId: 'u1',
    rules: partyRules,
    standings: partyPlayers,
    total: partyPlayers.length,
    started: const MatchStarted(
      matchId: 'm1',
      quiz: {'title': 'مين قال الإفيه ده؟', 'itemCount': 8, 'lang': 'ar-EG'},
      mode: {'slug': 'party'},
      rules: partyRules,
      players: partyPlayers,
      hostUserId: 'u1',
      finale: true,
    ),
    phase: PhaseInfo(
      phase: phase,
      phaseSeq: 9,
      itemIdx: itemIdx,
      itemCount: 8,
      endsAt: DateTime.now().add(const Duration(seconds: 18)).millisecondsSinceEpoch,
    ),
    item: inItem ? partyItem(itemIdx, finale: itemIdx >= 8) : null,
    picksUsed: const [6, 2],
    pickOutcomes: const {6: true, 2: true},
    myAnswer: const TextAnswer(_right),
    answerStatus: 'accepted',
    pick: itemIdx >= 8 ? null : 5,
    answered: 5,
    answeredIds: const {'u1', 'u2', 'u3', 'u4', 'u5'},
    peerAnswers: closed
        ? partyPeers
        : {
            for (final e in partyPeers.entries)
              if (e.key != 'u6') e.key: e.value,
          },
    reveal: reveal,
    finale: finale,
    podium: podium,
  );
}

const partyOnTable = FinaleState(
  difficulty: 'HARD',
  total: 6,
  wagered: 6,
  wagers: [
    FinaleWager(userId: 'u1', wager: 10, score: 18),
    FinaleWager(userId: 'u2', wager: 15, score: 15),
    FinaleWager(userId: 'u3', wager: 6, score: 11),
    FinaleWager(userId: 'u4', wager: 9, score: 9),
    FinaleWager(userId: 'u5', wager: 3, score: 6),
    FinaleWager(userId: 'u6', wager: 4, score: 4),
  ],
);
