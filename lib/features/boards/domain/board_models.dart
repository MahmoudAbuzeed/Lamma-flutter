import 'package:freezed_annotation/freezed_annotation.dart';

import '../../quiz/domain/quiz_detail.dart';
import 'ink.dart';

part 'board_models.freezed.dart';
part 'board_models.g.dart';

/// The games played on one board everyone sees, with no quiz (`rules.board`, contracts 0.45.0).
enum BoardKind {
  /// «العين السريعة»: two cards with one picture in common.
  quickEye('quick-eye'),

  /// «الفرق فين؟»: a photo and its copy, the same but for five places.
  differences('spot-the-difference'),

  /// «كروت الذاكرة»: closed cards, each picture with its riddle.
  memory('memory-pairs'),

  /// «ارسم وخمّن»: one draws a secret word, the others type what it is (contracts 0.46.0).
  draw('draw-and-guess');

  const BoardKind(this.wire);

  /// The game's key on the shelf, and the slug of its mode.
  final String wire;

  static BoardKind? of(String? wire) => values.where((b) => b.wire == wire).firstOrNull;
}

/// How long a game in a room goes on (`nextBoardLength`), and what each length means.
enum BoardLength {
  short('SHORT'),
  normal('NORMAL'),
  long('LONG');

  const BoardLength(this.wire);

  final String wire;

  static BoardLength fromWire(String? wire) =>
      values.firstWhere((l) => l.wire == wire, orElse: () => normal);

  /// Points that win, photos, pairs on the table, or the fewest drawings of a game: the
  /// server's own table.
  int targetOf(BoardKind kind) => switch (kind) {
    BoardKind.quickEye => const [5, 10, 15],
    BoardKind.differences => const [2, 3, 5],
    BoardKind.memory => const [6, 8, 10],
    BoardKind.draw => const [4, 8, 12],
  }[index];
}

/// A place where the two photos differ. [x] and [r] are fractions of the width, [y] of the
/// height.
@freezed
abstract class DiffSpot with _$DiffSpot {
  const factory DiffSpot({
    required double x,
    required double y,
    required double r,

    /// Its number among the photo's changes.
    int? spot,

    /// Who found it; null for a player alone, and for one nobody found.
    String? userId,
  }) = _DiffSpot;

  factory DiffSpot.fromJson(Map<String, dynamic> json) => _$DiffSpotFromJson(json);
}

@freezed
abstract class DiffPhoto with _$DiffPhoto {
  const factory DiffPhoto({
    required String id,
    @Default(1200) int width,
    @Default(800) int height,
    @Default('') String alt,
    @Default(1) int level,

    /// The photo and its edited copy.
    @Default(<PreloadEntry>[]) List<PreloadEntry> media,
  }) = _DiffPhoto;

  const DiffPhoto._();

  factory DiffPhoto.fromJson(Map<String, dynamic> json) => _$DiffPhotoFromJson(json);

  double get aspect => height == 0 ? 1.5 : width / height;

  List<String> get links => [for (final m in media) ?m.mediaLink];

  /// The same for both: the licence's credit, which says the photo was edited.
  String? get credit => media.firstOrNull?.attribution;
}

/// What a card of Memory shows once it is turned over.
@freezed
abstract class MemoryFace with _$MemoryFace {
  const factory MemoryFace({
    required String kind,

    /// A picture: its emoji, and what it is called.
    String? art,
    String? name,

    /// A riddle.
    String? text,
  }) = _MemoryFace;

  const MemoryFace._();

  factory MemoryFace.fromJson(Map<String, dynamic> json) => _$MemoryFaceFromJson(json);

  bool get isPicture => kind == 'picture';
}

@freezed
abstract class MemoryCard with _$MemoryCard {
  const factory MemoryCard({
    /// Null while the card is closed: the server never says what is under it.
    MemoryFace? face,

    /// Who found its pair.
    String? takenBy,
  }) = _MemoryCard;

  factory MemoryCard.fromJson(Map<String, dynamic> json) => _$MemoryCardFromJson(json);
}

/// A guess at a drawing that was not it.
typedef DrawGuess = ({String userId, String text});

/// A word as people call it, in both languages.
typedef DrawWord = ({String ar, String en});

DrawWord? drawWordOf(Object? raw) =>
    raw is Map ? (ar: raw['ar'] as String? ?? '', en: raw['en'] as String? ?? '') : null;

/// A doodle of a game played alone: it draws itself, and its name is known here only by the
/// salted hashes of what it may be called.
class Doodle {
  const Doodle({required this.lines, required this.letters, required this.keys});

  factory Doodle.fromJson(Map<String, dynamic> j) => Doodle(
    lines: [
      for (final l in j['lines'] as List<dynamic>? ?? const [])
        [for (final v in l as List<dynamic>) (v as num).toInt()],
    ],
    letters: {
      for (final e in (j['letters'] as Map? ?? const {}).entries) '${e.key}': _ints(e.value),
    },
    keys: {...(j['keys'] as List<dynamic>? ?? const []).cast<String>()},
  );

  final List<List<int>> lines;

  /// How long each part of its name is, by language.
  final Map<String, List<int>> letters;
  final Set<String> keys;
}

List<int> _ints(Object? raw) =>
    raw is List<dynamic> ? [for (final v in raw) (v as num).toInt()] : const [];

/// The board as this player may see it: in a room from the phases and moves of the match,
/// alone from the answers of the server. Nothing is worked out here but what the screen
/// already shows.
@freezed
abstract class BoardView with _$BoardView {
  const factory BoardView({
    required BoardKind kind,

    /// What ends the game: points, photos or pairs.
    @Default(0) int target,

    /// The board in play, from 0; -1 before the first.
    @Default(-1) int round,
    @Default(<String, int>{}) Map<String, int> scores,

    /// Quick Eye: the two cards, and after the deal the picture they share and who had it.
    @Default(<List<String>>[]) List<List<String>> cards,
    String? shared,
    String? winner,

    /// Spot the difference: the photo on screen, the changes found, and after it all five.
    DiffPhoto? photo,
    @Default(5) int total,
    @Default(1) int photos,
    @Default(<DiffSpot>[]) List<DiffSpot> found,
    @Default(<DiffSpot>[]) List<DiffSpot> spots,

    /// The photos are covered for this long after the phase opens, so both are there for all.
    @Default(0) int readyMs,

    /// Memory: the table, the cards open in this turn, whose turn it is, and how it ended.
    @Default(<MemoryCard>[]) List<MemoryCard> table,
    @Default(<int>[]) List<int> open,
    String? turn,
    bool? pair,

    /// Draw and guess: who draws, how many drawings the game has, and how long each part of
    /// the word is. The word itself is known to its player, to who guessed it, and to all
    /// at the end.
    String? drawer,
    @Default(1) int turns,
    @Default(<int>[]) List<int> letters,
    String? word,
    @Default(false) bool canChange,
    @Default(InkSheet()) InkSheet ink,

    /// The last guesses that were not it, and who had it, with what it gave them.
    @Default(<DrawGuess>[]) List<DrawGuess> guesses,
    @Default(<String, int>{}) Map<String, int> guessed,

    /// The board's outcome is on screen.
    @Default(false) bool ended,

    /// Until when this player waits after a wrong tap (this phone's clock), and the last one
    /// who missed.
    DateTime? frozenUntil,
    String? missedBy,
    @Default(0) int misses,
  }) = _BoardView;

  const BoardView._();

  /// The board a match will be played on, from its rules; null for any other match.
  static BoardView? ofRules(Map<String, dynamic>? rules) {
    final board = rules?['board'];
    if (board is! Map) return null;
    final kind = BoardKind.of(board['game'] as String?);
    return kind == null
        ? null
        : BoardView(kind: kind, target: (board['target'] as num?)?.toInt() ?? 0);
  }

  bool get isPlaying => round >= 0 && !ended;

  int scoreOf(String? userId) => scores[userId] ?? 0;

  bool frozenAt(DateTime now) => frozenUntil?.isAfter(now) ?? false;

  /// The board of a phase or a snapshot. What only the last board knew goes with it.
  BoardView onPhase(Map<String, dynamic>? raw, {required bool ended}) {
    if (raw == null) return this;
    final round = (raw['round'] as num?)?.toInt() ?? this.round;
    final cards = raw['cards'] as List<dynamic>? ?? const [];
    final memory = kind == BoardKind.memory;
    final same = round == this.round;
    final lines = raw['lines'];
    final table = memory ? [for (final c in cards) MemoryCard.fromJson(_map(c))] : this.table;
    return copyWith(
      round: round,
      ended: ended,
      scores: _scores(raw['scores']) ?? scores,
      readyMs: (raw['readyMs'] as num?)?.toInt() ?? 0,
      cards: memory ? const [] : [for (final c in cards) (c as List<dynamic>).cast<String>()],
      shared: raw['shared'] as String?,
      winner: raw['winner'] as String?,
      photo: raw['photo'] is Map ? DiffPhoto.fromJson(_map(raw['photo'])) : photo,
      total: (raw['total'] as num?)?.toInt() ?? total,
      photos: (raw['photos'] as num?)?.toInt() ?? photos,
      found: _spots(raw['found']) ?? found,
      spots: _spots(raw['spots']) ?? const [],
      table: table,
      turn: raw['turn'] as String?,
      pair: raw['pair'] as bool?,
      open: [
        if (memory)
          for (final (i, c) in table.indexed)
            if (c.face != null && c.takenBy == null) i,
      ],
      missedBy: null,
      drawer: raw['drawer'] as String?,
      turns: (raw['turns'] as num?)?.toInt() ?? turns,
      letters: raw['letters'] is List ? _ints(raw['letters']) : const [],
      word: raw['word'] as String? ?? (same ? word : null),
      canChange: raw['canChange'] as bool? ?? (same && canChange),
      // Only a snapshot brings the drawing; a phase leaves the one on screen.
      ink: lines is List
          ? const InkSheet().after({'lines': lines})
          : same
          ? ink
          : const InkSheet(),
      guesses: same ? guesses : const [],
      guessed: _scores(raw['guessed']) ?? const {},
    );
  }

  /// `match:board_move`: somebody missed, found a change, or turned a card over.
  BoardView onMove(Map<String, dynamic> d) {
    if ((d['round'] as num?)?.toInt() != round || ended) return this;
    final userId = d['userId'] as String?;
    switch (d['kind']) {
      case 'miss':
        return copyWith(missedBy: userId, misses: misses + 1);
      case 'found':
        final spot = d['spot'];
        if (spot is! Map) return this;
        return withFound(DiffSpot.fromJson(_map(spot)))
            .copyWith(scores: _scores(d['scores']) ?? scores);
      case 'open':
        final card = (d['card'] as num?)?.toInt();
        final face = d['face'];
        return card == null || face is! Map
            ? this
            : withOpen(card, MemoryFace.fromJson(_map(face)));
      case 'guess':
        final text = d['text'] as String? ?? '';
        final all = [...guesses, (userId: userId ?? '', text: text)];
        return copyWith(
          guesses: all.length > guessesKept ? all.sublist(all.length - guessesKept) : all,
        );
      case 'guessed':
        return copyWith(
          guessed: {...guessed, ?userId: (d['points'] as num?)?.toInt() ?? 0},
          scores: _scores(d['scores']) ?? scores,
        );
      case 'changed':
        return copyWith(letters: _ints(d['letters']), ink: const InkSheet());
    }
    return this;
  }

  static const int guessesKept = 20;

  /// `match:drawn`: more of the drawing, a line taken back, or a clean sheet.
  BoardView onDrawn(Map<String, dynamic> d) =>
      (d['round'] as num?)?.toInt() != round ? this : copyWith(ink: ink.after(d));

  /// `match:draw_word`: the word, to the player who draws it or has just guessed it.
  BoardView onWord(Map<String, dynamic> d) => (d['round'] as num?)?.toInt() != round
      ? this
      : copyWith(word: d['word'] as String?, canChange: d['canChange'] as bool? ?? false);

  BoardView withFound(DiffSpot s) =>
      found.any((f) => f.spot == s.spot) ? this : copyWith(found: [...found, s]);

  BoardView withOpen(int card, MemoryFace face) => card < 0 || card >= table.length
      ? this
      : copyWith(
          open: open.contains(card) ? open : [...open, card],
          table: [for (final (i, c) in table.indexed) i == card ? c.copyWith(face: face) : c],
        );

  /// Alone: the open cards close, or stay with [takenBy] when they are a pair.
  BoardView settleOpen({String? takenBy}) => copyWith(
    open: const [],
    table: [
      for (final (i, c) in table.indexed)
        open.contains(i)
            ? (takenBy == null ? const MemoryCard() : c.copyWith(takenBy: takenBy))
            : c,
    ],
  );

  static Map<String, dynamic> _map(Object? raw) => Map<String, dynamic>.from(raw! as Map);

  static Map<String, int>? _scores(Object? raw) =>
      raw is Map ? {for (final e in raw.entries) '${e.key}': (e.value as num).toInt()} : null;

  static List<DiffSpot>? _spots(Object? raw) =>
      raw is List<dynamic> ? [for (final s in raw) DiffSpot.fromJson(_map(s))] : null;
}

/// The one picture on both cards.
String? sharedPicture(List<List<String>> cards) =>
    cards.length < 2 ? null : cards[0].where(cards[1].contains).firstOrNull;

/// A tap of a minute of Quick Eye: the picture, and when, in ms from the start of the minute.
typedef EyeTap = ({String symbol, int at});

/// What a game played alone came to (`POST /boards/plays/{id}/finish`).
@freezed
abstract class BoardResult with _$BoardResult {
  const factory BoardResult({
    @Default(0) int score,

    /// The best before this game; null for the first.
    int? previousBest,
    @Default(false) bool record,
    @Default(0) int correct,
    @Default(0) int total,
    @Default(0) int ms,
    @Default(0) int xp,

    /// Memory: how many times two cards were turned over.
    int? turns,

    /// Spot the difference: the taps that found nothing, every change, and which were found.
    int? misses,
    @Default(<DiffSpot>[]) List<DiffSpot> spots,
    @Default(<int>[]) List<int> found,

    /// This round can be sent to a friend to beat.
    @Default(false) bool canDare,
  }) = _BoardResult;

  factory BoardResult.fromJson(Map<String, dynamic> json) => _$BoardResultFromJson(json);
}
