import 'dart:async';
import 'dart:math' as math;

import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../dares/data/dares_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/bank.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/play_outbox.dart';
import '../domain/answer_payload.dart';
import '../domain/play_models.dart';
import 'answer_checker.dart';
import 'choice_matcher.dart';
import 'play_session_state.dart';
import 'reveal_hold.dart';

part 'play_session.g.dart';

/// The solo play engine. Owns the item order, timers, local checks, lives,
/// wagers and the request the server scores. Widgets watch slices of the
/// state with `select` so a keystroke never rebuilds the page.
@riverpod
class PlaySession extends _$PlaySession {
  AnswerChecker? _checker;
  final Map<String, Future<CheckResult?>> _checks = {};
  final Map<String, ChoiceMatcher> _matchers = {};
  final Map<String, String?> _rightChoices = {};
  Timer? _revealTimer;
  void Function()? _afterReveal;

  @override
  PlaySessionState build(PlayArgs args) {
    ref
      ..cacheFor(const Duration(minutes: 10))
      ..onDispose(() => _revealTimer?.cancel());
    unawaited(_load());
    return const PlaySessionState();
  }

  QuizRepository get _repo => ref.read(quizRepositoryProvider);

  AnswerChecker? get checker => _checker;

  Future<void> _load() async {
    try {
      final level = args.difficulty.resolve(math.Random());
      final detail = await _detailToPlay(level);
      if (detail.locked) throw const PremiumLocked();
      var mode = detail.modeByRef(args.modeRef);
      mode ??= await ref.read(modesRepositoryProvider).get(args.modeRef);
      final doc = detail.doc;
      if (doc == null) {
        if (detail.topicFinished) throw const TopicFinished();
        throw StateError('quiz has no published document');
      }
      _checker = AnswerChecker(detail);
      final rules = applyDifficulty(mode.parsed, level);
      final seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
      var items = List<QuizItem>.of(doc.items);
      if (rules.order == OrderKind.random || doc.settings.shuffleItems) {
        items.shuffle(math.Random(seed));
      }
      BingoCard? bingo;
      if (rules.bingo.enabled) {
        bingo = await _repo.bingoCard(args.quizId, mode.ref, difficulty: level.wire);
      }
      state = state.copyWith(
        status: PlayStatus.ready,
        detail: detail,
        mode: mode,
        items: items,
        seed: seed,
        livesLeft: rules.minefield.enabled ? rules.minefield.lives : null,
        bingo: bingo,
        difficulty: level,
        effectiveRules: rules,
      );
    } catch (e) {
      state = state.copyWith(status: PlayStatus.error, error: e);
    }
  }

  /// The quiz as the play gets it. A topic is asked for again, for a round of [level]: the
  /// copy the quiz page cached is of any level, and can be a round this app already played.
  /// A play of this topic that waits in the outbox goes first, since the server deals the
  /// next round only once it lands. Without a connection the cached round is played, which
  /// the server scores without counting its questions twice.
  Future<QuizDetail> _detailToPlay(DifficultyLevel level) async {
    if (args.dare case final code?) return await ref.read(daresRepositoryProvider).round(code);
    final provider = quizDetailProvider(args.quizId);
    final cached = await ref.read(provider.future);
    if (!cached.card.isBank || cached.locked || cached.topicFinished) return cached;
    bool played(QuizDetail d) {
      final drawId = d.bank?.drawId;
      return drawId != null && ref.read(playedDrawsProvider).contains(drawId);
    }

    try {
      final outbox = ref.read(playOutboxProvider.notifier);
      if (ref.read(playOutboxProvider).any((p) => p.quizId == args.quizId)) await outbox.flush();
      var fresh = await _repo.detail(args.quizId, difficulty: level.wire);
      if (played(fresh)) {
        await outbox.flush();
        fresh = await _repo.detail(args.quizId, difficulty: level.wire);
      }
      if (played(fresh)) return cached;
      if (played(cached)) ref.invalidate(provider);
      return fresh;
    } on Object {
      // Whatever stops it, the cached round still plays.
      return cached;
    }
  }

  /// Starts the clock. Call once the preload is done.
  void start() {
    if (state.status != PlayStatus.ready) return;
    final now = DateTime.now();
    final seconds = state.clockSeconds;
    final DateTime? deadline = seconds == null ? null : now.add(Duration(seconds: seconds));
    state = state.copyWith(
      status: PlayStatus.running,
      startedAt: now,
      deadline: deadline,
      itemShownAt: now,
    );
  }

  /// Marks the current item as shown (paged formats call this on page change).
  void itemShown(int index) {
    if (!state.canAnswer) return;
    final now = DateTime.now();
    final perItem = state.perItemTimeMs;
    state = state.copyWith(
      currentIndex: index,
      itemShownAt: now,
      deadline: perItem == null ? state.deadline : now.add(Duration(milliseconds: perItem)),
      pendingWager: null,
    );
  }

  /// The next button of a quiz that waits, on an answered question still held up: moves the play on,
  /// to the next question or to its end. A paged quiz goes in order, so an open question
  /// is answered (or passed) first and nothing here jumps past it.
  void nextItem() {
    if (state.isRevealing) _endReveal();
  }

  /// «معرفش» on an open typed question of a paged quiz: it counts as a miss, and the
  /// question waits with its right answer like any other answered one.
  void passItem() {
    if (!state.canAnswer || !state.isPaged) return;
    final cur = state.currentItem;
    if (cur == null || state.isAnswered(cur.id)) return;
    _record(cur.id, const TextAnswer(''), correct: false, passed: true);
  }

  int _latency() {
    final shown = state.itemShownAt ?? state.startedAt ?? DateTime.now();
    final ms = DateTime.now().difference(shown).inMilliseconds;
    return math.max(250, ms);
  }

  void placeWager(int points) {
    final (lo, hi) = state.wagerRange;
    state = state.copyWith(pendingWager: points.clamp(lo, hi));
  }

  void revealHint(String itemId) =>
      state = state.copyWith(hintsRevealed: {...state.hintsRevealed, itemId});

  /// What the player has on the question on screen and has not sent: typed text, or a
  /// slider moved without its confirm. A plain field, not state: it changes on every
  /// keystroke and nothing draws it. When the time runs out it counts as the answer.
  AnswerPayload? _pending;
  String? _pendingItemId;

  /// Keeps [payload] (null for nothing) as the unsent answer of [itemId].
  void setPending(String itemId, AnswerPayload? payload) {
    _pending = payload;
    _pendingItemId = payload == null ? null : itemId;
  }

  /// The typed field's text as it stands, kept for the question on screen.
  void setPendingText(String text) {
    final id = state.currentItem?.id;
    if (id == null) return;
    setPending(id, text.trim().isEmpty ? null : TextAnswer(text));
  }

  /// Time ran out on the question on screen: what the player typed or set counts as
  /// their answer, judged as if they had sent it. True when it was recorded.
  bool _sendPending() {
    final id = _pendingItemId;
    final payload = _pending;
    _pending = null;
    _pendingItemId = null;
    if (id == null || payload == null || !state.canAnswer) return false;
    if (state.currentItem?.id != id || state.isAnswered(id)) return false;
    if (payload is TextAnswer) {
      if (_typableChoice()?.id == id) {
        sendTypedChoice(payload.text);
        return state.isAnswered(id);
      }
      if (answerTyped(payload.text, candidates: [id]) != null) return true;
      _record(id, payload, correct: false);
      return true;
    }
    answer(id, payload);
    return state.isAnswered(id);
  }

  /// Typed path: returns the hit item id, or null on a miss.
  String? answerTyped(String text, {Iterable<String>? candidates}) {
    if (!state.canAnswer) return null;
    final checker = _checker;
    if (checker == null) return null;
    final pool = candidates ?? (state.isPaged ? state.currentOpenIds : state.openItemIds);
    final result = checker.checkTyped(text, pool);
    if (result is Hit) {
      _record(result.itemId, TextAnswer(text), correct: true);
      return result.itemId;
    }
    return null;
  }

  /// A keystroke on a choice question being typed: text that names the right choice
  /// answers it. Nothing wrong is said while typing; the send key judges.
  String? typeChoice(String text) {
    final item = _typableChoice();
    if (item == null) return null;
    final right = _rightChoice(item);
    if (right == null || _matcherOf(item).match(text) != right) return null;
    _record(item.id, OptionAnswer(right), correct: true, typed: text);
    return item.id;
  }

  /// The send key of a choice question being typed: what was typed is judged now. Text
  /// that names a choice answers with it; anything else is a miss. Returns the verdict,
  /// null when nothing was sent or only the server can tell.
  bool? sendTypedChoice(String text) {
    final item = _typableChoice();
    if (item == null || text.trim().isEmpty) return null;
    final picked = _matcherOf(item).match(text, words: true);
    if (picked == null) {
      _record(item.id, TextAnswer(text), correct: false, typed: text);
      return false;
    }
    final correct = switch (_checker?.check(item.id, InputKind.mcq, OptionAnswer(picked))) {
      Hit() => true,
      Miss() => false,
      _ => null,
    };
    _record(item.id, OptionAnswer(picked), correct: correct, typed: text);
    return correct;
  }

  /// The open choice question on screen, when its choices are words that can be typed.
  QuizItem? _typableChoice() {
    if (!state.canAnswer || !state.isPaged) return null;
    final item = state.currentItem;
    if (item == null || state.isAnswered(item.id) || !typableChoices(item)) return null;
    return item;
  }

  ChoiceMatcher _matcherOf(QuizItem item) => _matchers[item.id] ??= ChoiceMatcher({
    for (final o in item.input.options ?? const <Option>[]) o.id: o.text ?? '',
  }, opts: state.doc?.settings.matchOptions ?? NormalizeOptions.defaults);

  /// The right choice as the salted keys tell it; null without keys.
  String? _rightChoice(QuizItem item) => _rightChoices.putIfAbsent(item.id, () {
    final checker = _checker;
    if (checker == null || !checker.available) return null;
    for (final o in item.input.options ?? const <Option>[]) {
      if (checker.check(item.id, InputKind.mcq, OptionAnswer(o.id)) is Hit) return o.id;
    }
    return null;
  });

  /// Explicit submit of a typed guess (minefield / sudden death only): a miss
  /// costs a life and is charged to the first open item.
  void submitTypedMiss(String text) {
    if (!state.canAnswer) return;
    final open = state.openItemIds;
    if (open.isEmpty) return;
    _record(open.first, TextAnswer(text), correct: false);
  }

  /// Discrete answer (option, true/false, region, emoji). Returns correctness
  /// when known locally.
  bool? answer(String itemId, AnswerPayload payload) {
    if (!state.canAnswer || state.isAnswered(itemId)) return null;
    final item = state.doc?.itemById(itemId);
    if (item == null) return null;
    final check = _checker?.check(itemId, item.input.kind, payload) ?? const Unknown();
    final correct = switch (check) {
      Hit() => true,
      Miss() => false,
      Unknown() => null,
    };
    _record(itemId, payload, correct: correct);
    return correct;
  }

  /// CLICKABLE: a pool chip answers whichever open item owns it. A wrong chip
  /// only costs an item in minefield / sudden death modes.
  String? answerChip(String chipId) {
    if (!state.canAnswer) return null;
    final checker = _checker;
    final open = state.openItemIds;
    if (checker == null || open.isEmpty) return null;
    final payload = RegionAnswer(chipId);
    for (final id in open) {
      if (checker.check(id, InputKind.tapRegion, payload) is Hit) {
        _record(id, payload, correct: true);
        return id;
      }
    }
    if (state.rules.minefield.enabled || state.rules.suddenDeath) {
      _record(open.first, payload, correct: false);
    } else {
      state = state.copyWith(wrongAttempts: {...state.wrongAttempts, chipId});
    }
    return null;
  }

  /// PICTURE_CLICK / MAP: a tapped region answers the current open prompt.
  bool? answerRegion(String regionId) {
    final open = state.openItemIds;
    if (open.isEmpty) return null;
    return answer(open.first, RegionAnswer(regionId));
  }

  /// MAP pin drop: a point answers the current open prompt. Always server-checked,
  /// so the verdict arrives later (null now).
  bool? answerPoint(double lat, double lng) {
    final open = state.openItemIds;
    if (open.isEmpty) return null;
    return answer(open.first, PointAnswer(lat, lng));
  }

  /// Whole-document submit (ORDER_UP, SORTABLE): one payload for every item.
  void answerAll(AnswerPayload payload) {
    if (!state.canAnswer) return;
    final doc = state.doc;
    if (doc == null) return;
    final kind = doc.items.first.input.kind;
    final results =
        _checker?.checkAll(doc.items.map((i) => i.id), kind, payload) ?? const <String, bool>{};
    final latency = _latency();
    final answers = Map<String, ItemAnswer>.of(state.answers);
    for (final item in doc.items) {
      answers[item.id] = ItemAnswer(
        payload: payload,
        latencyMs: latency,
        correct: results[item.id],
      );
    }
    state = state.copyWith(answers: answers, lastAnsweredId: doc.items.last.id);
    _rescore();
    _finishIfDone(StopReason.completed);
  }

  void _record(
    String itemId,
    AnswerPayload payload, {
    required bool? correct,
    bool passed = false,
    String? typed,
  }) {
    final rules = state.rules;
    final answers = Map<String, ItemAnswer>.of(state.answers)
      ..[itemId] = ItemAnswer(
        payload: payload,
        latencyMs: _latency(),
        correct: correct,
        passed: passed,
        typed: typed,
        wager: state.pendingWager,
        reveal: _localReveal(itemId, payload, correct),
      );
    var lives = state.livesLeft;
    var stop = StopReason.none;
    var wrong = state.wrongAttempts;
    if (correct == false) {
      wrong = {...wrong, itemId};
      if (rules.suddenDeath) stop = StopReason.suddenDeath;
      if (lives != null) {
        lives -= 1;
        if (lives <= 0) stop = StopReason.eliminated;
      }
    }
    var marked = state.bingoMarked;
    if (correct == true && state.bingo != null && payload is RegionAnswer) {
      marked = {...marked, payload.regionId};
      if (_bingoLines(marked) > 0) stop = StopReason.bingo;
    }
    state = state.copyWith(
      answers: answers,
      livesLeft: lives,
      wrongAttempts: wrong,
      bingoMarked: marked,
      pendingWager: null,
      lastAnsweredId: itemId,
    );
    _rescore();
    // The server settles what the keys cannot, and a quiz that waits shows the fact with the
    // verdict, which only the server has.
    if (correct == null || state.waitsForPlayer) unawaited(_serverCheck(itemId, payload));
    final policy = ref.read(revealHoldPolicyProvider);
    final waits = policy.waits && state.waitsForPlayer;
    if (stop != StopReason.none) {
      if (waits) {
        _enterReveal(null, () => _finish(stop), ends: stop);
      } else if (policy.fatal == Duration.zero) {
        _finish(stop);
      } else {
        _enterReveal(policy.fatal, () => _finish(stop));
      }
      return;
    }
    void moveOn() {
      _advance();
      _finishIfDone(StopReason.completed);
    }

    if (waits) {
      _enterReveal(null, moveOn);
      return;
    }
    // A MAP prompt changes on answer like a paged item, so its verdict gets the same hold.
    final paged = state.isPaged || state.detail?.card.format == QuizFormat.map;
    final hold = policy.holdFor(rules, paged: paged);
    if (hold == Duration.zero) {
      moveOn();
      return;
    }
    _enterReveal(hold, moveOn);
  }

  /// The right answer, worked out from the salted keys so MCQ, true/false, emoji and map
  /// items can show it at once; the server's reveal still wins for everything else.
  Reveal? _localReveal(String itemId, AnswerPayload payload, bool? correct) {
    final checker = _checker;
    final item = state.doc?.itemById(itemId);
    if (correct == null || checker == null || !checker.available || item == null) return null;
    switch (item.input.kind) {
      case InputKind.mcq:
        for (final o in item.input.options ?? const <Option>[]) {
          if (checker.check(itemId, InputKind.mcq, OptionAnswer(o.id)) is Hit) {
            return Reveal(optionId: o.id);
          }
        }
        return null;
      case InputKind.trueFalse:
        if (payload is! TrueFalseAnswer) return null;
        return Reveal(value: correct ? payload.value : !payload.value);
      case InputKind.emoji:
        for (final e in item.input.emojiOptions ?? const <String>[]) {
          if (checker.check(itemId, InputKind.emoji, EmojiAnswer(e)) is Hit) {
            return Reveal(emoji: e);
          }
        }
        return null;
      case InputKind.tapRegion:
        for (final r in state.doc?.regions ?? const <Region>[]) {
          if (checker.check(itemId, InputKind.tapRegion, RegionAnswer(r.id)) is Hit) {
            return Reveal(regionId: r.id);
          }
        }
        return null;
      default:
        return null;
    }
  }

  /// Holds on the answered question, then runs [then]: after [hold], or with no [hold] once
  /// the player moves on. [ends] is what [then] will stop the play with, if it does.
  void _enterReveal(Duration? hold, void Function() then, {StopReason ends = StopReason.none}) {
    _revealTimer?.cancel();
    _afterReveal = then;
    state = state.copyWith(
      phase: PlayPhase.reveal,
      revealStartedAt: DateTime.now(),
      awaitingNext: hold == null,
      pendingStop: ends,
    );
    _revealTimer = hold == null ? null : Timer(hold, _endReveal);
  }

  void _endReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
    final then = _afterReveal;
    _afterReveal = null;
    if (!state.isRunning) return;
    _leaveReveal();
    then?.call();
  }

  /// Back to taking answers. A hold that waited for the player took nothing from the play:
  /// a quiz-level clock gets that time back, and it stays out of the play's duration. A
  /// per-item clock starts again with the next question.
  void _leaveReveal() {
    if (!state.isRevealing) return;
    final since = state.revealStartedAt;
    final waited = state.awaitingNext && since != null
        ? DateTime.now().difference(since)
        : Duration.zero;
    final deadline = state.deadline;
    state = state.copyWith(
      phase: PlayPhase.question,
      revealStartedAt: null,
      awaitingNext: false,
      pendingStop: StopReason.none,
      heldMs: state.heldMs + waited.inMilliseconds,
      deadline: deadline == null || state.perItemTimeMs != null ? deadline : deadline.add(waited),
    );
  }

  void _cancelReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _afterReveal = null;
  }

  void _advance() {
    if (!state.isRunning) return;
    final items = state.items;
    if (state.rules.order == OrderKind.forced || state.waitsForPlayer) {
      final next = items.indexWhere((i) => !state.isAnswered(i.id), state.currentIndex);
      final idx = next >= 0 ? next : items.indexWhere((i) => !state.isAnswered(i.id));
      if (idx >= 0 && idx != state.currentIndex) itemShown(idx);
    }
  }

  /// Completed rows, columns and diagonals, counted like the server's
  /// `countLines` (one answer can complete two lines at once).
  int _bingoLines(Set<String> marked) {
    final card = state.bingo;
    if (card == null) return 0;
    final n = card.size;
    bool at(int r, int c) => marked.contains(card.cells[r * n + c].id);
    bool full(bool Function(int i) cell) => List.generate(n, cell).every((x) => x);
    var lines = 0;
    for (var r = 0; r < n; r++) {
      if (full((c) => at(r, c))) lines++;
    }
    for (var c = 0; c < n; c++) {
      if (full((r) => at(r, c))) lines++;
    }
    if (full((i) => at(i, i))) lines++;
    if (full((i) => at(i, n - 1 - i))) lines++;
    return lines;
  }

  /// Mirrors the server's scoring. With [finished], unanswered items are
  /// scored as misses after the answered ones, in document order, as the
  /// server does: they cost the minimum bet in wager modes and the wrong-answer
  /// penalty elsewhere.
  void _rescore({bool finished = false}) {
    final doc = state.doc;
    if (doc == null) return;
    final items = <PlayScoreItem>[];
    for (final item in state.items) {
      final a = state.answers[item.id];
      if (a == null) continue;
      items.add(
        PlayScoreItem(
          itemId: item.id,
          isCorrect: a.correct ?? false,
          closeness: a.closeness,
          latencyMs: a.latencyMs,
          difficulty: item.difficulty ?? state.detail?.card.difficulty ?? Difficulty.medium,
          wager: a.wager,
          extra: item.extra,
        ),
      );
    }
    if (finished) {
      for (final item in doc.items) {
        if (item.extra || state.answers.containsKey(item.id)) continue;
        items.add(
          PlayScoreItem(
            itemId: item.id,
            isCorrect: false,
            latencyMs: 0,
            difficulty: item.difficulty ?? state.detail?.card.difficulty ?? Difficulty.medium,
          ),
        );
      }
    }
    final score = scorePlay(items, state.rules, perItemTimeMs: state.perItemTimeMs);
    final perItem = {for (final p in score.perItem) p.itemId: p};
    final answers = state.answers.map(
      (id, a) => MapEntry(id, a.copyWith(points: perItem[id]?.points ?? 0)),
    );
    final last = score.perItem.isEmpty ? 0 : score.perItem.last.streak;
    final card = state.bingo;
    final bonus = card == null
        ? 0
        : _bingoLines(state.bingoMarked) *
              (card.lineBonus > 0 ? card.lineBonus : state.rules.scoring.basePoints * card.size);
    state = state.copyWith(localScore: score.score + bonus, streak: last, answers: answers);
  }

  /// The right answer of an item the player left open. The play result carries none for
  /// those, and the check call answers with the item's reveal whatever is sent.
  Future<Reveal?> revealOf(String itemId) async {
    final detail = state.detail;
    if (detail == null) return null;
    try {
      final res = await _repo.check(
        args.quizId,
        version: detail.card.publishedVersion ?? 1,
        itemId: itemId,
        payload: const TextAnswer(''),
        modeId: state.mode?.ref,
      );
      return res.reveal;
    } on Object {
      return null;
    }
  }

  /// Asks the server about an answer. It settles what the keys cannot (a slider, a pin on
  /// the map), and for any answer brings what the document leaves out: the fact, and the
  /// right answer where the keys do not tell it (a typed question that was missed). A
  /// verdict the keys gave stands; the play is scored by the server either way.
  Future<void> _serverCheck(String itemId, AnswerPayload payload) async {
    final detail = state.detail;
    if (detail == null) return;
    final modeId = state.mode?.ref;
    final future = _checks.putIfAbsent('$itemId:${payload.toJson()}', () async {
      try {
        return await _repo.check(
          args.quizId,
          version: detail.card.publishedVersion ?? 1,
          itemId: itemId,
          payload: payload,
          modeId: modeId,
        );
      } on Object {
        // The fact is an extra and the play result carries the verdict again.
        return null;
      }
    });
    final res = await future;
    if (res == null || !ref.mounted) return;
    final a = state.answers[itemId];
    if (a == null) return;
    final known = a.correct != null;
    final fact = res.explanation?.trim() ?? '';
    final answers = Map<String, ItemAnswer>.of(state.answers)
      ..[itemId] = a.copyWith(
        correct: known ? a.correct : res.isCorrect,
        closeness: known ? a.closeness : res.closeness,
        reveal: known ? a.reveal ?? res.reveal : res.reveal,
        revealMediaId: res.reveal?.mediaId ?? a.revealMediaId,
        explanation: fact.isEmpty ? a.explanation : fact,
      );
    state = state.copyWith(answers: answers);
    if (!known) _rescore();
  }

  /// PICTURE_BOX: a local hit still needs the server to tell which picture.
  Future<String?> revealMedia(String itemId) async {
    final a = state.answers[itemId];
    final detail = state.detail;
    if (a == null || detail == null) return a?.revealMediaId;
    if (a.revealMediaId != null) return a.revealMediaId;
    try {
      final res = await _repo.check(
        args.quizId,
        version: detail.card.publishedVersion ?? 1,
        itemId: itemId,
        payload: a.payload,
      );
      final answers = Map<String, ItemAnswer>.of(state.answers)
        ..[itemId] = a.copyWith(revealMediaId: res.reveal?.mediaId, reveal: res.reveal);
      state = state.copyWith(answers: answers);
      return res.reveal?.mediaId;
    } on ApiException {
      return null;
    }
  }

  void onTimeUp() {
    if (!state.isRunning) return;
    if (state.isRevealing) {
      // A clock that stands still through the hold cannot run out; any other really did.
      if (state.clockFrozenAt != null) return;
      _cancelReveal();
      _finish(StopReason.timeUp);
      return;
    }
    if (state.perItemTimeMs != null) {
      // Per-item timer: what the player typed or set counts; with nothing, the item is
      // lost. Then move on.
      final cur = state.currentItem;
      if (cur != null && !state.isAnswered(cur.id)) {
        final open = state.openItemIds;
        if (open.isEmpty || state.rules.order != OrderKind.forced && !state.waitsForPlayer) {
          _finish(StopReason.timeUp);
          return;
        }
        if (!_sendPending()) _record(cur.id, const TextAnswer(''), correct: false);
      }
      if (state.isRunning && !state.isRevealing && state.allAnswered) {
        _finish(StopReason.completed);
      }
      return;
    }
    // One clock for the quiz: the question on screen takes what was typed or set, then
    // the play ends.
    if (state.waitsForPlayer && _sendPending()) {
      if (!state.isRunning) return;
      if (state.isRevealing) _cancelReveal();
    }
    _finish(StopReason.timeUp);
  }

  /// The app went to the background: hidden, not merely inactive (a call banner,
  /// Control Center). With one clock for the quiz any time away is time to look
  /// answers up, so the play stays off the leaderboard; under a per-item timer
  /// the open question is lost as if its time ran out. Leaving during a reveal,
  /// or after answering, costs nothing.
  LeftAppCost appHidden() {
    if (!state.isRunning) return LeftAppCost.none;
    final now = DateTime.now();
    if (state.perItemTimeMs == null) {
      final first = !state.leftApp;
      state = state.copyWith(leftApp: true, awaySince: now);
      return first ? LeftAppCost.unranked : LeftAppCost.none;
    }
    state = state.copyWith(awaySince: now);
    final cur = state.currentItem;
    if (state.isRevealing || cur == null || state.isAnswered(cur.id)) return LeftAppCost.none;
    state = state.copyWith(leftApp: true);
    onTimeUp();
    return LeftAppCost.questionLost;
  }

  /// The app is back. Under a per-item timer, a question that came up while it
  /// was away was never seen, so its clock starts now.
  void appShown() {
    final since = state.awaySince;
    if (since == null) return;
    state = state.copyWith(awaySince: null);
    if (!state.canAnswer || state.perItemTimeMs == null) return;
    final cur = state.currentItem;
    final shown = state.itemShownAt;
    if (cur == null || state.isAnswered(cur.id) || shown == null || shown.isBefore(since)) {
      return;
    }
    itemShown(state.currentIndex);
  }

  void giveUp() {
    if (!state.isRunning) return;
    _cancelReveal();
    _finish(StopReason.gaveUp);
  }

  void _finishIfDone(StopReason reason) {
    if (state.isRunning && state.allAnswered) _finish(reason);
  }

  void _finish(StopReason reason) {
    _cancelReveal();
    _leaveReveal();
    state = state.copyWith(status: PlayStatus.finished, stopReason: reason, deadline: null);
    _rescore(finished: true);
    final drawId = state.detail?.bank?.drawId;
    if (drawId != null) ref.read(playedDrawsProvider.notifier).add(drawId);
    unawaited(submit());
  }

  PlayRequest buildRequest() {
    final s = state;
    final answers = <PlayAnswer>[];
    final whole = s.detail?.card.format.submitsWholeDocument ?? false;
    for (final item in s.items) {
      final a = s.answers[item.id];
      if (a == null) continue;
      if (a.payload is TextAnswer && (a.payload as TextAnswer).text.isEmpty) continue;
      answers.add(
        PlayAnswer(
          itemId: item.id,
          payload: a.payload,
          latencyMs: a.latencyMs,
          wager: s.isWagerMode ? a.wager : null,
        ),
      );
    }
    if (whole && answers.isEmpty && s.answers.isNotEmpty) {
      final first = s.answers.values.first;
      for (final item in s.items) {
        answers.add(
          PlayAnswer(itemId: item.id, payload: first.payload, latencyMs: first.latencyMs),
        );
      }
    }
    final duration = s.startedAt == null
        ? 0
        : DateTime.now().difference(s.startedAt!).inMilliseconds - s.heldMs;
    return PlayRequest(
      version: s.detail?.card.publishedVersion ?? 1,
      modeId: s.mode?.ref ?? args.modeRef,
      durationMs: math.max(duration, answers.fold<int>(0, (sum, a) => sum + a.latencyMs)),
      finished: s.stopReason != StopReason.gaveUp,
      gaveUp: s.stopReason == StopReason.gaveUp,
      leftApp: s.leftApp,
      context: args.context,
      packId: args.packId,
      cardSeed: s.bingo?.cardSeed,
      difficulty: s.difficulty?.wire,
      dare: args.dare,
      answers: answers,
    );
  }

  Future<void> submit() async {
    if (state.status == PlayStatus.submitting ||
        state.status == PlayStatus.submitted ||
        state.queued) {
      return;
    }
    final request = state.lastRequest ?? buildRequest();
    state = state.copyWith(status: PlayStatus.submitting, lastRequest: request, error: null);
    try {
      final result = await _repo.submitPlay(args.quizId, request);
      state = state.copyWith(status: PlayStatus.submitted, result: result);
      ref.read(progressVersionProvider.notifier).bump();
      ref.invalidate(quizDetailProvider(args.quizId));
      if (args.dare case final code?) ref.invalidate(dareProvider(code));
    } on ApiNetworkError catch (e) {
      // Never reached the server: keep it and send it once back online.
      final userId = ref.read(authControllerProvider).user?.id;
      if (userId == null) {
        state = state.copyWith(status: PlayStatus.finished, error: e);
        return;
      }
      await ref
          .read(playOutboxProvider.notifier)
          .add(userId: userId, quizId: args.quizId, body: request.toJson());
      state = state.copyWith(status: PlayStatus.finished, queued: true, error: null);
    } on ApiException catch (e) {
      state = state.copyWith(status: PlayStatus.finished, error: e);
    }
  }
}
