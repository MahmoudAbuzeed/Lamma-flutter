import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/media/picture_cache.dart';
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
enum BoardTap { right, wrong, open, ignored }

@freezed
abstract class SoloBoard with _$SoloBoard {
  const factory SoloBoard({
    required BoardView board,
    @Default(SoloStage.dealing) SoloStage stage,

    /// Null for a game with no clock.
    DateTime? endsAt,
    int? limitMs,

    /// The best score before this game.
    int? best,

    /// Memory: times two cards were turned over.
    @Default(0) int turns,
    BoardResult? result,
    Object? error,
  }) = _SoloBoard;

  const SoloBoard._();

  /// Points a player alone has are under this name.
  static const me = 'me';

  int get score => board.scoreOf(me);
}

/// One game with no quiz, played alone. The server deals and judges; only Quick Eye is judged
/// here as it is played (which picture two cards share is there to be seen), and its taps are
/// scored again by the server at the end.
@riverpod
class SoloBoardController extends _$SoloBoardController {
  /// A right tap shows the picture on both cards for this long before the next two.
  static const eyeBeat = Duration(milliseconds: 420);

  /// Two cards that are not a pair stay open for this long, unless the next one is turned.
  static const closeAfter = Duration(milliseconds: 1400);

  /// The count before a game starts; photos that take longer are waited for, up to [pictureWait].
  static const count = Duration(seconds: 3);
  static const pictureWait = Duration(seconds: 12);

  String? _playId;
  List<List<List<String>>> _deals = const [];
  final _taps = <EyeTap>[];
  DateTime? _startedAt;
  int _freezeMs = 2000;
  Timer? _clock;
  Timer? _beat;
  bool _busy = false;

  BoardsRepository get _repo => ref.read(boardsRepositoryProvider);

  @override
  SoloBoard build(BoardKind game) {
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
    _startedAt = null;
    _busy = false;
    state = SoloBoard(board: BoardView(kind: game));
    try {
      final d = await _repo.start(game);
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
      if (board.photo case final photo?) {
        await ref
            .read(pictureCacheProvider)
            .warm(photo.links)
            .timeout(pictureWait, onTimeout: () {});
        if (!ref.mounted) return;
      }
      state = state.copyWith(
        board: board,
        stage: SoloStage.ready,
        best: (d['best'] as num?)?.toInt(),
        limitMs: (d['limitMs'] as num?)?.toInt(),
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
    final limit = state.limitMs;
    state = state.copyWith(
      stage: SoloStage.playing,
      endsAt: limit == null ? null : now.add(Duration(milliseconds: limit)),
    );
    if (limit != null) _clock = Timer(Duration(milliseconds: limit), finish);
    if (game == BoardKind.differences) {
      try {
        // The server's clock starts here too; it starts by itself when this does not arrive.
        await _repo.move(_playId!, {'ready': true});
      } catch (_) {}
    }
  }

  bool get _playing => state.stage == SoloStage.playing;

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
    } catch (e) {
      if (ref.mounted && id == _playId) {
        state = state.copyWith(stage: SoloStage.failed, error: e);
      }
    }
  }

  /// After a failure: score the game again when there is one, else deal another.
  Future<void> retry() => _startedAt == null ? deal() : finish();
}
