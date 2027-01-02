import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show hashKey, normalize;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/media/picture_cache.dart';
import '../../dares/data/dares_repository.dart';
import '../../progress/data/progress_repository.dart';
import '../domain/board_models.dart';
import 'boards_repository.dart';

part 'solo_board_controller.freezed.dart';
part 'solo_board_controller.g.dart';

enum SoloStage {
  /// The game is being dealt, and its pictures brought.
  dealing,

  /// Everything is here: the count before the clock starts.
  ready,
  playing,

  /// Over; its score is on the way.
  scoring,
  done,

  /// It could not be dealt or scored ([SoloBoard.error]).
  failed,
}

/// What a tap came to, for the sound and the touch that go with it.
///
/// [close] is a guess a letter or two away from the word.
enum BoardTap { right, wrong, close, open, ignored }

@freezed
abstract class SoloBoard with _$SoloBoard {
  const factory SoloBoard({
    required BoardView board,

    /// The server's name for the game on screen, to dare others with its round.
    String? playId,
    @Default(SoloStage.dealing) SoloStage stage,

    /// Null for a game with no clock.
    DateTime? endsAt,
    int? limitMs,

    /// The best score before this game.
    int? best,

    /// Memory: times two cards were turned over.
    @Default(0) int turns,

    /// Draw and guess: the doodles to name (`board.round` is the one on screen), and how one
    /// ended: its word, and the points it gave (none for one that was not named).
    @Default(<Doodle>[]) List<Doodle> doodles,
    String? credit,
    @Default(255) int doodleSide,
    DrawWord? word,
    int? gained,

    /// The doodle on screen is named, or given up: the next one is on its way.
    @Default(false) bool named,
    BoardResult? result,
    Object? error,
  }) = _SoloBoard;

  const SoloBoard._();

  /// Points a player alone has are under this name.
  static const me = 'me';

  int get score => board.scoreOf(me);

  Doodle? get doodle => doodles.elementAtOrNull(board.round);
}

/// One game with no quiz, played alone. The server deals and judges; only Quick Eye is judged
/// here as it is played (which picture two cards share is there to be seen), and its taps are
/// scored again by the server at the end. A doodle's name is known here by its hashes, so it is
/// taken as it is typed; the server still says what it is and what it gives.
@riverpod
class SoloBoardController extends _$SoloBoardController {
  /// A right tap shows the picture on both cards for this long before the next two.
  static const eyeBeat = Duration(milliseconds: 420);

  /// Two cards that are not a pair stay open for this long, unless the next one is turned.
  static const closeAfter = Duration(milliseconds: 1400);

  /// The count before a game starts; photos that take longer are waited for, up to [pictureWait].
  static const count = Duration(seconds: 3);
  static const pictureWait = Duration(seconds: 12);

  /// A doodle's name stays on screen for this long before the next one.
  static const nameShown = Duration(milliseconds: 1900);

  String? _playId;
  List<List<List<String>>> _deals = const [];
  final _taps = <EyeTap>[];
  DateTime? _startedAt;
  int _freezeMs = 2000;
  int _itemMs = 25000;
  String _salt = '';
  late DateTime _itemAt;
  Timer? _clock;
  Timer? _beat;
  bool _busy = false;

  /// Doodles given up while the server could not be asked. It is still on the first of them, and
  /// takes no name for a later one until it is told.
  final _untold = <int>[];
  Future<void>? _telling;

  /// Spot the difference: the call that starts the server's clock. A tap waits for it, or the
  /// two would change the game at once and one be refused.
  Future<void>? _opening;

  BoardsRepository get _repo => ref.read(boardsRepositoryProvider);

  @override
  SoloBoard build(BoardKind game, {String? dareCode, String? set}) {
    ref.onDispose(_stop);
    Future.microtask(deal);
    return SoloBoard(board: BoardView(kind: game));
  }

  void _stop() {
    _clock?.cancel();
    _beat?.cancel();
  }

  /// A new game, in place of the one on screen.
  Future<void> deal() async {
    if (!ref.mounted) return;
    _stop();
    _playId = null;
    _taps.clear();
    _untold.clear();
    _telling = null;
    _opening = null;
    _startedAt = null;
    _busy = false;
    state = SoloBoard(board: BoardView(kind: game));
    try {
      final code = dareCode;
      final d = code == null
          ? await _repo.start(game, set: set)
          : await ref.read(daresRepositoryProvider).play(code);
      if (!ref.mounted) return;
      _playId = d['playId'] as String?;
      _freezeMs = (d['freezeMs'] as num?)?.toInt() ?? _freezeMs;
      _deals = [
        for (final deal in d['deals'] as List<dynamic>? ?? const [])
          [for (final card in deal as List<dynamic>) (card as List<dynamic>).cast<String>()],
      ];
      final board = state.board.onPhase({
        ...d,
        'round': 0,
        if (_deals.isNotEmpty) 'cards': _deals.first,
      }, ended: false);
      _itemMs = (d['itemMs'] as num?)?.toInt() ?? _itemMs;
      _salt = d['salt'] as String? ?? '';
      if (board.photo case final photo?) {
        await ref
            .read(pictureCacheProvider)
            .warm(photo.links)
            .timeout(pictureWait, onTimeout: () {});
        if (!ref.mounted) return;
      }
      state = state.copyWith(
        board: board,
        playId: _playId,
        stage: SoloStage.ready,
        best: (d['best'] as num?)?.toInt(),
        limitMs: (d['limitMs'] as num?)?.toInt() ?? (game == BoardKind.draw ? _itemMs : null),
        doodles: [
          for (final x in d['doodles'] as List<dynamic>? ?? const [])
            Doodle.fromJson(Map<String, dynamic>.from(x as Map)),
        ],
        doodleSide: (d['side'] as num?)?.toInt() ?? 255,
        credit: d['credit'] as String?,
      );
      _clock = Timer(count, _begin);
    } catch (e) {
      if (ref.mounted) state = state.copyWith(stage: SoloStage.failed, error: e);
    }
  }

  Future<void> _begin() async {
    if (!ref.mounted || state.stage != SoloStage.ready) return;
    final now = DateTime.now();
    _startedAt = now;
    if (game == BoardKind.draw) {
      _showDoodle(0);
      return;
    }
    final limit = state.limitMs;
    state = state.copyWith(
      stage: SoloStage.playing,
      endsAt: limit == null ? null : now.add(Duration(milliseconds: limit)),
    );
    if (limit != null) _clock = Timer(Duration(milliseconds: limit), finish);
    if (game == BoardKind.differences) {
      _opening = _open(_playId!);
    }
  }

  /// The server's clock starts here too; it starts by itself when this does not arrive.
  Future<void> _open(String id) async {
    try {
      await _repo.move(id, {'ready': true});
    } catch (_) {}
  }

  bool get _playing => state.stage == SoloStage.playing;

  /// A move is on its way to the server.
  @visibleForTesting
  bool get isNaming => _busy;

  // ─── Quick Eye ────────────────────────────────────────────────────

  BoardTap tapPicture(String symbol) {
    final board = state.board;
    final now = DateTime.now();
    if (!_playing || board.ended || board.frozenAt(now)) return BoardTap.ignored;
    _taps.add((symbol: symbol, at: now.difference(_startedAt!).inMilliseconds));
    if (symbol != sharedPicture(board.cards)) {
      _freeze(now);
      return BoardTap.wrong;
    }
    state = state.copyWith(
      board: board.copyWith(ended: true, shared: symbol, scores: {SoloBoard.me: state.score + 1}),
    );
    _beat?.cancel();
    _beat = Timer(eyeBeat, () {
      if (!ref.mounted || !_playing) return;
      final next = state.score;
      if (next >= _deals.length) {
        unawaited(finish());
        return;
      }
      state = state.copyWith(
        board: state.board.copyWith(round: next, cards: _deals[next], shared: null, ended: false),
      );
    });
    return BoardTap.right;
  }

  void _freeze(DateTime now, [int? ms]) {
    state = state.copyWith(
      board: state.board.copyWith(
        frozenUntil: now.add(Duration(milliseconds: ms ?? _freezeMs)),
        misses: state.board.misses + 1,
      ),
    );
  }

  // ─── Spot the difference ──────────────────────────────────────────

  /// A tap at ([x], [y]), fractions of the photo. Throws when the server could not be asked.
  Future<BoardTap> tapPhoto(double x, double y) async {
    if (!_playing || _busy || state.board.frozenAt(DateTime.now())) return BoardTap.ignored;
    final id = _playId!;
    _busy = true;
    try {
      await _opening;
      final d = await _repo.move(id, {'x': x, 'y': y});
      if (!ref.mounted || id != _playId) return BoardTap.ignored;
      final spot = d['spot'];
      switch (d['status']) {
        case 'right' || 'taken' when spot is Map:
          final board = state.board.withFound(DiffSpot.fromJson(Map<String, dynamic>.from(spot)));
          final found = board.found.length;
          final more = found > state.board.found.length;
          state = state.copyWith(board: board.copyWith(scores: {SoloBoard.me: found}));
          if (found >= board.total) unawaited(finish());
          return more ? BoardTap.right : BoardTap.ignored;
        case 'wrong' || 'frozen':
          _freeze(DateTime.now(), (d['freezeMs'] as num?)?.toInt());
          return d['status'] == 'wrong' ? BoardTap.wrong : BoardTap.ignored;
        case 'late':
          unawaited(finish());
      }
      return BoardTap.ignored;
    } finally {
      _busy = false;
    }
  }

  // ─── Memory ───────────────────────────────────────────────────────

  Future<BoardTap> turnCard(int card) async {
    final board = state.board;
    if (!_playing || _busy || card >= board.table.length || board.table[card].takenBy != null) {
      return BoardTap.ignored;
    }
    // The two of the turn before close as the next one begins.
    final settled = board.open.length >= 2;
    if (!settled && board.open.contains(card)) return BoardTap.ignored;
    final id = _playId!;
    _busy = true;
    _beat?.cancel();
    if (settled) state = state.copyWith(board: board.settleOpen());
    try {
      final d = await _repo.move(id, {'card': card});
      if (!ref.mounted || id != _playId) return BoardTap.ignored;
      final face = d['face'];
      if (d['status'] != 'open' || face is! Map) return BoardTap.ignored;
      var next = state.board.withOpen(card, MemoryFace.fromJson(Map<String, dynamic>.from(face)));
      final pair = d['pair'] as bool?;
      if (pair ?? false) {
        next = next
            .settleOpen(takenBy: SoloBoard.me)
            .copyWith(scores: {SoloBoard.me: state.score + 1});
      }
      state = state.copyWith(
        board: next.copyWith(pair: pair),
        turns: state.turns + (pair == null ? 0 : 1),
      );
      if (pair == false) _beat = Timer(closeAfter, _close);
      if (d['done'] == true) unawaited(finish());
      return switch (pair) {
        null => BoardTap.open,
        true => BoardTap.right,
        false => BoardTap.wrong,
      };
    } finally {
      _busy = false;
    }
  }

  void _close() {
    if (ref.mounted && state.board.open.length >= 2) {
      state = state.copyWith(board: state.board.settleOpen());
    }
  }

  // ─── Draw and guess ───────────────────────────────────────────────

  void _showDoodle(int i) {
    if (i >= state.doodles.length) {
      unawaited(finish());
      return;
    }
    final now = DateTime.now();
    _itemAt = now;
    _busy = false;
    state = state.copyWith(
      stage: SoloStage.playing,
      board: state.board.copyWith(round: i),
      endsAt: now.add(Duration(milliseconds: _itemMs)),
      word: null,
      gained: null,
      named: false,
    );
    _clock?.cancel();
    _clock = Timer(Duration(milliseconds: _itemMs), () => unawaited(passDoodle()));
    // The connection may be back: told now, this doodle's time is counted from its start.
    unawaited(_tellPassed(_playId!).then<void>((_) {}, onError: (_) {}));
  }

  /// Gives up, on the server too, the doodles passed while it could not be asked.
  Future<void> _tellPassed(String id) async {
    if (_telling == null && _untold.isEmpty) return;
    final telling = _telling ??= _tell(id);
    try {
      await telling;
    } finally {
      if (identical(_telling, telling)) _telling = null;
    }
  }

  Future<void> _tell(String id) async {
    while (_untold.isNotEmpty && id == _playId) {
      final item = _untold.first;
      await _repo.move(id, {'item': item, 'ms': _itemMs, 'pass': true});
      _untold.remove(item);
    }
  }

  bool _isName(String text) {
    final typed = normalize(text);
    return typed.isNotEmpty && (state.doodle?.keys.contains(hashKey(typed, _salt)) ?? false);
  }

  /// The text as it is typed: a right name is taken at once, anything else is only waited on.
  Future<BoardTap> typeDoodle(String text) =>
      _playing && !state.named && _isName(text) ? sendDoodle(text) : Future.value(BoardTap.ignored);

  /// A name the player sent. Throws when the server could not be asked.
  Future<BoardTap> sendDoodle(String text) async {
    if (!_playing || state.named || _busy || text.trim().isEmpty) return BoardTap.ignored;
    final right = _isName(text);
    final d = await _name({'text': text.trim()}, settled: right);
    return switch (d?['status']) {
      'right' => BoardTap.right,
      'close' => BoardTap.close,
      'wrong' => BoardTap.wrong,
      _ => BoardTap.ignored,
    };
  }

  /// The player does not know it, or its time is up: its name is shown.
  Future<void> passDoodle() async {
    if (!_playing || state.named || _busy) return;
    try {
      await _name({'pass': true}, settled: true);
    } catch (_) {
      // Nothing came back: the doodle is left without its name, and the game goes on.
      if (!ref.mounted || !_playing || state.named) return;
      _untold.add(state.board.round);
      _settleDoodle(null, 0);
    }
  }

  /// [settled]: the doodle is over whatever the server answers, so its clock stops now.
  Future<Map<String, dynamic>?> _name(Map<String, dynamic> move, {required bool settled}) async {
    final id = _playId!;
    final item = state.board.round;
    final ms = DateTime.now().difference(_itemAt).inMilliseconds;
    _busy = true;
    if (settled) _clock?.cancel();
    try {
      await _tellPassed(id);
      final d = await _repo.move(id, {'item': item, 'ms': ms, ...move});
      if (!ref.mounted || id != _playId || item != state.board.round) return null;
      if (d['word'] != null) {
        _settleDoodle(drawWordOf(d['word']), (d['points'] as num?)?.toInt() ?? 0);
      } else if (settled) {
        _goOn(move, ms);
      }
      return d;
    } catch (_) {
      if (ref.mounted && id == _playId && settled && move['pass'] == null) _goOn(move, ms);
      rethrow;
    } finally {
      _busy = false;
    }
  }

  /// A doodle whose clock was stopped and that nothing settled: one given up is left without its
  /// name, and for any other the time goes on where it was, so the name can be sent again.
  void _goOn(Map<String, dynamic> move, int ms) {
    if (state.named) return;
    if (move['pass'] == true) return _settleDoodle(null, 0);
    _clock = Timer(
      Duration(milliseconds: (_itemMs - ms).clamp(3000, _itemMs)),
      () => unawaited(passDoodle()),
    );
  }

  void _settleDoodle(DrawWord? word, int points) {
    _clock?.cancel();
    final item = state.board.round;
    state = state.copyWith(
      word: word,
      gained: points,
      named: true,
      endsAt: null,
      board: state.board.copyWith(scores: {SoloBoard.me: state.score + points}),
    );
    _beat?.cancel();
    _beat = Timer(nameShown, () {
      if (ref.mounted && _playing && state.board.round == item) _showDoodle(item + 1);
    });
  }

  // ─── The end ──────────────────────────────────────────────────────

  /// Ends the game: its time is up, everything is found, or the player gives up on the rest.
  /// Asked again after a failure, it sends the same game.
  Future<void> finish() async {
    final id = _playId;
    if (id == null || state.stage == SoloStage.scoring || state.stage == SoloStage.done) return;
    _stop();
    state = state.copyWith(stage: SoloStage.scoring, error: null);
    try {
      final result = await _repo.finish(id, taps: game == BoardKind.quickEye ? _taps : null);
      if (!ref.mounted || id != _playId) return;
      state = state.copyWith(
        stage: SoloStage.done,
        result: result,
        board: state.board.copyWith(
          ended: true,
          frozenUntil: null,
          spots: result.spots,
          scores: {SoloBoard.me: state.score},
        ),
      );
      ref.invalidate(progressProvider);
      if (dareCode case final code?) ref.invalidate(dareProvider(code));
    } catch (e) {
      if (ref.mounted && id == _playId) {
        state = state.copyWith(stage: SoloStage.failed, error: e);
      }
    }
  }

  /// After a failure: score the game again when there is one, else deal another.
  Future<void> retry() => _startedAt == null ? deal() : finish();
}
