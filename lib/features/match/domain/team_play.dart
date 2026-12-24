import 'package:freezed_annotation/freezed_annotation.dart';

part 'team_play.freezed.dart';
part 'team_play.g.dart';

/// The two sides of a Teams match: 0 is red, 1 is blue.
const List<int> teamSides = [0, 1];

/// One side as the server has it (`TeamRow`): who is on it, who its captain
/// is, and what it made so far.
@freezed
abstract class TeamRow with _$TeamRow {
  const factory TeamRow({
    required int team,

    /// Null until the side is named.
    String? name,
    String? captainId,
    @Default(0) int score,

    /// 1 for the side ahead, and for both when the match is level.
    @Default(1) int rank,
    @Default(0) int streak,
    @Default(<String>[]) List<String> members,
  }) = _TeamRow;

  factory TeamRow.fromJson(Map<String, dynamic> json) => _$TeamRowFromJson(json);
}

/// My side's locked answer (`match:team_answer`, snapshot `teamAnswer`).
@freezed
abstract class TeamAnswer with _$TeamAnswer {
  const factory TeamAnswer({
    String? byUserId,
    Map<String, dynamic>? payload,
    @Default(false) bool auto,
  }) = _TeamAnswer;

  factory TeamAnswer.fromJson(Map<String, dynamic> json) => _$TeamAnswerFromJson(json);
}

/// A side's answer once it is shown (`match:reveal.perTeam`).
@freezed
abstract class TeamReveal with _$TeamReveal {
  const factory TeamReveal({
    required int team,

    /// Who locked it, or whose suggestion was sent; null for a side with no answer.
    String? byUserId,

    /// Nobody locked: the server sent what most of the side suggested.
    @Default(false) bool auto,
    Map<String, dynamic>? payload,
    @Default(false) bool isCorrect,
    @Default(0) int ms,
    @Default(0) int points,
    @Default(0) int streak,
  }) = _TeamReveal;

  factory TeamReveal.fromJson(Map<String, dynamic> json) => _$TeamRevealFromJson(json);
}

/// A Teams match as this player may see it: the two sides, and for the open
/// question what my side suggested and locked. The other side's suggestions
/// never reach this device before the reveal; only that it locked does.
@freezed
abstract class TeamPlay with _$TeamPlay {
  const factory TeamPlay({
    @Default(<TeamRow>[]) List<TeamRow> rows,

    /// What each member of my side suggested for the open question, mine included.
    @Default(<String, Map<String, dynamic>>{}) Map<String, Map<String, dynamic>> suggestions,

    /// The sides that have answered the open question.
    @Default(<int>{}) Set<int> locked,
    TeamAnswer? answer,

    /// My lock is on its way to the server.
    @Default(false) bool locking,

    /// Sides whose points for the open question are already in [rows], so the
    /// reveal must not add them again: the server scores a side as it locks.
    @Default(<int>{}) Set<int> counted,
  }) = _TeamPlay;

  const TeamPlay._();

  static List<TeamRow> rowsOf(Object? raw) {
    final rows = [
      for (final r in raw is List ? raw : const <Object?>[])
        if (r is Map) TeamRow.fromJson(Map<String, dynamic>.from(r)),
    ]..sort((a, b) => a.team.compareTo(b.team));
    return rows;
  }

  TeamRow? row(int? team) {
    for (final r in rows) {
      if (r.team == team) return r;
    }
    return null;
  }

  int? teamOf(String userId) {
    for (final r in rows) {
      if (r.members.contains(userId)) return r.team;
    }
    return null;
  }

  bool isCaptain(String? userId) => userId != null && rows.any((r) => r.captainId == userId);

  int scoreOf(int team) => row(team)?.score ?? 0;

  /// The side ahead, or null when the match is level.
  int? get leader {
    final first = [
      for (final r in rows)
        if (r.rank == 1) r.team,
    ];
    return first.length == 1 ? first.single : null;
  }

  /// A new question: nothing suggested, nothing locked.
  TeamPlay onItem() => copyWith(
    suggestions: const {},
    locked: const {},
    answer: null,
    locking: false,
    counted: const {},
  );

  /// A table from the server. While a question is open ([open]) a side that
  /// has locked is already scored in it: the shown scores stay, so the change
  /// of captain that brought the table does not give the answer away.
  TeamPlay onTable(Object? raw, {required bool open}) {
    final next = rowsOf(raw);
    if (next.isEmpty) return this;
    if (rows.isEmpty) return copyWith(rows: next, counted: open ? locked : counted);
    if (!open) return copyWith(rows: next);
    return copyWith(
      rows: [
        for (final r in next)
          switch (row(r.team)) {
            final TeamRow old => r.copyWith(score: old.score, rank: old.rank, streak: old.streak),
            null => r,
          },
      ],
    );
  }

  TeamPlay onSuggestion(String userId, Map<String, dynamic>? payload) => copyWith(
    suggestions: payload == null
        ? ({...suggestions}..remove(userId))
        : {...suggestions, userId: payload},
  );

  TeamPlay onLocked(int team) => copyWith(locked: {...locked, team});

  /// My side's answer. The captain's is also what the captain suggested.
  TeamPlay onAnswer({required int team, required TeamAnswer answer}) => copyWith(
    answer: answer,
    locking: false,
    locked: {...locked, team},
    suggestions: switch ((answer.byUserId, answer.payload)) {
      (final String by, final Map<String, dynamic> payload) => {...suggestions, by: payload},
      _ => suggestions,
    },
  );

  /// The question's points, for the sides they are not counted for yet.
  TeamPlay onReveal(List<TeamReveal> perTeam) {
    if (perTeam.isEmpty) return this;
    final next = [
      for (final r in rows)
        switch (perTeam.where((p) => p.team == r.team).firstOrNull) {
          final TeamReveal p when !counted.contains(r.team) => r.copyWith(
            score: r.score + p.points,
            streak: p.streak,
          ),
          _ => r,
        },
    ];
    return copyWith(rows: _ranked(next), locking: false, counted: teamSides.toSet());
  }

  /// Level on points is left as the server last had it: it breaks a tie by
  /// more than the points, and says so in its next table.
  static List<TeamRow> _ranked(List<TeamRow> rows) {
    if (rows.length != 2 || rows[0].score == rows[1].score) return rows;
    final ahead = rows[0].score > rows[1].score ? 0 : 1;
    return [for (final (i, r) in rows.indexed) r.copyWith(rank: i == ahead ? 1 : 2)];
  }
}
