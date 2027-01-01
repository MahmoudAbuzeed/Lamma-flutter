/// Mode rules exactly as `contracts/schemas/mode-rules.schema.json` and the
/// server's `mode-rules.ts`. Parsing merges a partial object over the
/// official defaults so user modes with missing blocks still load.
library;

enum TimerKind { quiz, perItem, none }

enum OrderKind { free, forced, random }

enum HintsKind { always, afterSeconds, never }

enum Difficulty { easy, medium, hard, expert }

extension DifficultyWire on Difficulty {
  String get wire => name.toUpperCase();

  static Difficulty? tryParse(String? value) {
    if (value == null) return null;
    for (final d in Difficulty.values) {
      if (d.wire == value) return d;
    }
    return null;
  }
}

class TimerRule {
  const TimerRule({required this.kind, required this.seconds});

  final TimerKind kind;
  final int seconds;

  TimerRule merge(Map<String, dynamic>? json) {
    if (json == null) return this;
    return TimerRule(
      kind: _enumFrom(TimerKind.values, json['kind'], kind),
      seconds: _intFrom(json['seconds'], seconds),
    );
  }

  Map<String, dynamic> toJson() => {'kind': kind.name, 'seconds': seconds};
}

class SpeedConfig {
  const SpeedConfig({required this.minFraction, required this.exponent});

  final double minFraction;
  final double exponent;

  SpeedConfig merge(Map<String, dynamic>? json) {
    if (json == null) return this;
    return SpeedConfig(
      minFraction: _doubleFrom(json['minFraction'], minFraction),
      exponent: _doubleFrom(json['exponent'], exponent),
    );
  }

  Map<String, dynamic> toJson() => {'minFraction': minFraction, 'exponent': exponent};
}

class StreakConfig {
  const StreakConfig({required this.startAt, required this.perStep, required this.cap});

  final int startAt;
  final double perStep;
  final double cap;

  StreakConfig merge(Map<String, dynamic>? json) {
    if (json == null) return this;
    return StreakConfig(
      startAt: _intFrom(json['startAt'], startAt),
      perStep: _doubleFrom(json['perStep'], perStep),
      cap: _doubleFrom(json['cap'], cap),
    );
  }

  Map<String, dynamic> toJson() => {'startAt': startAt, 'perStep': perStep, 'cap': cap};
}

class ScoringConfig {
  const ScoringConfig({
    required this.basePoints,
    required this.difficultyMult,
    required this.speed,
    required this.streak,
    required this.wrongPenalty,
  });

  final int basePoints;

  /// Keyed by the wire difficulty (`EASY`, `MEDIUM`, `HARD`, `EXPERT`).
  final Map<String, double> difficultyMult;
  final SpeedConfig speed;
  final StreakConfig streak;
  final int wrongPenalty;

  double multiplierFor(Difficulty difficulty) => difficultyMult[difficulty.wire] ?? 1;

  ScoringConfig merge(Map<String, dynamic>? json) {
    if (json == null) return this;
    final mult = Map<String, double>.of(difficultyMult);
    final jsonMult = json['difficultyMult'];
    if (jsonMult is Map) {
      for (final entry in jsonMult.entries) {
        final v = entry.value;
        if (v is num) mult[entry.key as String] = v.toDouble();
      }
    }
    return ScoringConfig(
      basePoints: _intFrom(json['basePoints'], basePoints),
      difficultyMult: mult,
      speed: speed.merge(json['speed'] as Map<String, dynamic>?),
      streak: streak.merge(json['streak'] as Map<String, dynamic>?),
      wrongPenalty: _intFrom(json['wrongPenalty'], wrongPenalty),
    );
  }

  Map<String, dynamic> toJson() => {
    'basePoints': basePoints,
    'difficultyMult': difficultyMult,
    'speed': speed.toJson(),
    'streak': streak.toJson(),
    'wrongPenalty': wrongPenalty,
  };
}

class MinefieldRule {
  const MinefieldRule({required this.enabled, required this.lives});

  final bool enabled;
  final int lives;

  MinefieldRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : MinefieldRule(
          enabled: _boolFrom(json['enabled'], enabled),
          lives: _intFrom(json['lives'], lives),
        );

  Map<String, dynamic> toJson() => {'enabled': enabled, 'lives': lives};
}

class WagerRule {
  const WagerRule({required this.enabled, required this.min, required this.max});

  final bool enabled;
  final int min;
  final int max;

  WagerRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : WagerRule(
          enabled: _boolFrom(json['enabled'], enabled),
          min: _intFrom(json['min'], min),
          max: _intFrom(json['max'], max),
        );

  Map<String, dynamic> toJson() => {'enabled': enabled, 'min': min, 'max': max};
}

class TeamRule {
  const TeamRule({required this.enabled, required this.size, this.captain = false});

  final bool enabled;
  final int size;

  /// `answer: 'captain'`: two teams formed in the lobby, one answer each per question. Off
  /// (`'each'`, or no key) is the older rule, where players answer alone.
  final bool captain;

  TeamRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : TeamRule(
          enabled: _boolFrom(json['enabled'], enabled),
          size: _intFrom(json['size'], size),
          captain: json.containsKey('answer') ? json['answer'] == 'captain' : captain,
        );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'size': size,
    if (captain) 'answer': 'captain',
  };
}

class BuzzerRule {
  const BuzzerRule({required this.enabled, required this.lockoutAfterWrong});

  final bool enabled;
  final bool lockoutAfterWrong;

  BuzzerRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : BuzzerRule(
          enabled: _boolFrom(json['enabled'], enabled),
          lockoutAfterWrong: _boolFrom(json['lockoutAfterWrong'], lockoutAfterWrong),
        );

  Map<String, dynamic> toJson() => {'enabled': enabled, 'lockoutAfterWrong': lockoutAfterWrong};
}

class BingoRule {
  const BingoRule({required this.enabled, required this.size});

  final bool enabled;
  final int size;

  BingoRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : BingoRule(enabled: _boolFrom(json['enabled'], enabled), size: _intFrom(json['size'], size));

  Map<String, dynamic> toJson() => {'enabled': enabled, 'size': size};
}

class ToleranceRule {
  const ToleranceRule({required this.sliderPct, required this.mapKm, this.mapReachKm});

  final double sliderPct;
  final double mapKm;

  /// A dropped pin scores by how near it is, down to nothing at this distance
  /// (`closenessFromPin`, contracts 0.43.0); null scores it by [mapKm].
  final double? mapReachKm;

  ToleranceRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : ToleranceRule(
          sliderPct: _doubleFrom(json['sliderPct'], sliderPct),
          mapKm: _doubleFrom(json['mapKm'], mapKm),
          mapReachKm: (json['mapReachKm'] as num?)?.toDouble() ?? mapReachKm,
        );

  Map<String, dynamic> toJson() => {
    'sliderPct': sliderPct,
    'mapKm': mapKm,
    'mapReachKm': ?mapReachKm,
  };
}

class PartyFinaleRule {
  const PartyFinaleRule({
    required this.enabled,
    required this.voteSeconds,
    required this.wagerSeconds,
    this.bets = defaultBets,
  });

  /// The finale bets a mode stored without `bets` offers (contracts 0.37.0).
  static const defaultBets = [0, 10, 20];

  final bool enabled;
  final int voteSeconds;
  final int wagerSeconds;

  /// The only bets the finale takes, lowest first: the answer wins or loses
  /// the bet, and so does sending no answer.
  final List<int> bets;

  PartyFinaleRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : PartyFinaleRule(
          enabled: _boolFrom(json['enabled'], enabled),
          voteSeconds: _intFrom(json['voteSeconds'], voteSeconds),
          wagerSeconds: _intFrom(json['wagerSeconds'], wagerSeconds),
          bets: _betsFrom(json['bets'], bets),
        );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'voteSeconds': voteSeconds,
    'wagerSeconds': wagerSeconds,
    'bets': bets,
  };
}

List<int> _betsFrom(Object? raw, List<int> fallback) {
  if (raw is! List) return fallback;
  final bets = {
    for (final b in raw)
      if (b is num && b >= 0) b.toInt(),
  }.toList()..sort();
  return bets.isEmpty ? fallback : List.unmodifiable(bets);
}

/// How a party match is paced (`rules.party.flow`). A missing key is [referee].
enum PartyFlow {
  /// The host paces REVEAL and LEADERBOARD; answers stay private until then.
  referee('referee'),

  /// The game a group plays around a table: answers are shown to players who
  /// have sent theirs, LOCKED waits for the host, a LEADERBOARD follows every
  /// item, the host may correct their own row, and the finale bets are shown
  /// before the last question.
  table('table');

  const PartyFlow(this.wire);
  final String wire;

  static PartyFlow fromWire(Object? v) => v == 'table' ? table : referee;
}

/// Party mode: confidence picks 1..N spent once each, a host who paces the
/// match (and referees or plays), and a voted, wagered finale question.
class PartyRule {
  const PartyRule({
    required this.enabled,
    required this.hostPlays,
    required this.uniquePicks,
    required this.reviewSeconds,
    required this.finale,
    this.flow = PartyFlow.referee,
  });

  final bool enabled;
  final bool hostPlays;
  final bool uniquePicks;

  /// Safety timeout of the host-paced phases.
  final int reviewSeconds;
  final PartyFinaleRule finale;

  /// Chosen per match by the host; stored modes leave the key out.
  final PartyFlow flow;

  bool get isTable => enabled && flow == PartyFlow.table;

  PartyRule merge(Map<String, dynamic>? json) => json == null
      ? this
      : PartyRule(
          enabled: _boolFrom(json['enabled'], enabled),
          hostPlays: _boolFrom(json['hostPlays'], hostPlays),
          uniquePicks: _boolFrom(json['uniquePicks'], uniquePicks),
          reviewSeconds: _intFrom(json['reviewSeconds'], reviewSeconds),
          finale: finale.merge(json['finale'] as Map<String, dynamic>?),
          flow: json.containsKey('flow') ? PartyFlow.fromWire(json['flow']) : flow,
        );

  /// The `referee` flow is written as no key, as the server stores it.
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'hostPlays': hostPlays,
    'uniquePicks': uniquePicks,
    'reviewSeconds': reviewSeconds,
    'finale': finale.toJson(),
    if (flow == PartyFlow.table) 'flow': flow.wire,
  };
}

/// How the choice questions of a game are answered (`rules.answerWay`), one way for the
/// whole game: tapping a choice, or typing the answer with the choices hidden.
enum AnswerWay {
  choices,
  typing;

  static AnswerWay fromWire(Object? v) => v == 'typing' ? typing : choices;
}

class ModeRules {
  const ModeRules({
    required this.timer,
    required this.order,
    required this.minefield,
    required this.hints,
    required this.hintDelaySec,
    required this.showWrongInRed,
    required this.giveUpAllowed,
    required this.revealAtEnd,
    required this.scoring,
    required this.wager,
    required this.team,
    required this.buzzer,
    required this.suddenDeath,
    required this.bingo,
    required this.tolerance,
    this.party = defaultParty,
    this.answerWay = AnswerWay.choices,
    this.coversPicture = false,
  });

  /// Merges a partial rules object over the defaults (`mergeRules`).
  factory ModeRules.fromJson(Map<String, dynamic>? json) => defaults.merge(json);

  static const ScoringConfig defaultScoring = ScoringConfig(
    basePoints: 1000,
    difficultyMult: {'EASY': 1, 'MEDIUM': 1.25, 'HARD': 1.5, 'EXPERT': 2},
    speed: SpeedConfig(minFraction: 0.5, exponent: 1),
    streak: StreakConfig(startAt: 3, perStep: 0.1, cap: 0.5),
    wrongPenalty: 0,
  );

  static const PartyRule defaultParty = PartyRule(
    enabled: false,
    hostPlays: false,
    uniquePicks: true,
    reviewSeconds: 120,
    finale: PartyFinaleRule(enabled: true, voteSeconds: 15, wagerSeconds: 20),
  );

  static const ModeRules defaults = ModeRules(
    timer: TimerRule(kind: TimerKind.quiz, seconds: 300),
    order: OrderKind.free,
    minefield: MinefieldRule(enabled: false, lives: 1),
    hints: HintsKind.always,
    hintDelaySec: 0,
    showWrongInRed: true,
    giveUpAllowed: true,
    revealAtEnd: true,
    scoring: defaultScoring,
    wager: WagerRule(enabled: false, min: 0, max: 1000),
    team: TeamRule(enabled: false, size: 2),
    buzzer: BuzzerRule(enabled: false, lockoutAfterWrong: true),
    suddenDeath: false,
    bingo: BingoRule(enabled: false, size: 5),
    tolerance: ToleranceRule(sliderPct: 5, mapKm: 100),
  );

  final TimerRule timer;
  final OrderKind order;
  final MinefieldRule minefield;
  final HintsKind hints;
  final int hintDelaySec;
  final bool showWrongInRed;
  final bool giveUpAllowed;
  final bool revealAtEnd;
  final ScoringConfig scoring;
  final WagerRule wager;
  final TeamRule team;
  final BuzzerRule buzzer;
  final bool suddenDeath;
  final BingoRule bingo;
  final ToleranceRule tolerance;
  final PartyRule party;

  /// Set by the host for one match; a mode never carries it, so missing is choices.
  final AnswerWay answerWay;

  /// `pictureCover: tiles` (contracts 0.43.0): the question's picture starts covered and its
  /// tiles lift evenly over the question's time.
  final bool coversPicture;

  /// Two teams answer together and a captain locks for each (the server's `isTeamPlay`).
  bool get isTeamPlay => team.enabled && team.captain;

  /// These rules at the [seconds] a room's host chose for a question, which replace the clock
  /// of any mode that times each one (the server's `withStartOptions`); null leaves them.
  ModeRules withItemSeconds(int? seconds) =>
      seconds == null || timer.kind != TimerKind.perItem || seconds == timer.seconds
      ? this
      : merge({
          'timer': {'seconds': seconds},
        });

  ModeRules merge(Map<String, dynamic>? json) {
    if (json == null) return this;
    return ModeRules(
      timer: timer.merge(json['timer'] as Map<String, dynamic>?),
      order: _enumFrom(OrderKind.values, json['order'], order),
      minefield: minefield.merge(json['minefield'] as Map<String, dynamic>?),
      hints: _enumFrom(HintsKind.values, json['hints'], hints),
      hintDelaySec: _intFrom(json['hintDelaySec'], hintDelaySec),
      showWrongInRed: _boolFrom(json['showWrongInRed'], showWrongInRed),
      giveUpAllowed: _boolFrom(json['giveUpAllowed'], giveUpAllowed),
      revealAtEnd: _boolFrom(json['revealAtEnd'], revealAtEnd),
      scoring: scoring.merge(json['scoring'] as Map<String, dynamic>?),
      wager: wager.merge(json['wager'] as Map<String, dynamic>?),
      team: team.merge(json['team'] as Map<String, dynamic>?),
      buzzer: buzzer.merge(json['buzzer'] as Map<String, dynamic>?),
      suddenDeath: _boolFrom(json['suddenDeath'], suddenDeath),
      bingo: bingo.merge(json['bingo'] as Map<String, dynamic>?),
      tolerance: tolerance.merge(json['tolerance'] as Map<String, dynamic>?),
      party: party.merge(json['party'] as Map<String, dynamic>?),
      answerWay: json.containsKey('answerWay') ? AnswerWay.fromWire(json['answerWay']) : answerWay,
      coversPicture: json.containsKey('pictureCover')
          ? json['pictureCover'] == 'tiles'
          : coversPicture,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'timer': timer.toJson(),
    'order': order.name,
    'minefield': minefield.toJson(),
    'hints': hints.name,
    'hintDelaySec': hintDelaySec,
    'showWrongInRed': showWrongInRed,
    'giveUpAllowed': giveUpAllowed,
    'revealAtEnd': revealAtEnd,
    'scoring': scoring.toJson(),
    'wager': wager.toJson(),
    'team': team.toJson(),
    'buzzer': buzzer.toJson(),
    'suddenDeath': suddenDeath,
    'bingo': bingo.toJson(),
    'tolerance': tolerance.toJson(),
    'party': party.toJson(),
    if (answerWay != AnswerWay.choices) 'answerWay': answerWay.name,
    if (coversPicture) 'pictureCover': 'tiles',
  };

  /// Mirror of the server's `validateRuleCombination`; error strings are the
  /// server's, so the Mode Builder can show them before submitting.
  List<String> validateCombination(Iterable<String> formats) {
    final errors = <String>[];
    if (wager.enabled && timer.kind != TimerKind.perItem) {
      errors.add('wager requires a per-item timer');
    }
    if (buzzer.enabled && timer.kind != TimerKind.perItem) {
      errors.add('buzzer requires a per-item timer');
    }
    if (bingo.enabled && !formats.every((f) => f == 'CLICKABLE')) {
      errors.add('bingo applies to CLICKABLE quizzes only');
    }
    if (minefield.enabled && minefield.lives < 1) {
      errors.add('minefield lives must be at least 1');
    }
    if (suddenDeath && minefield.enabled) {
      errors.add('suddenDeath and minefield are mutually exclusive');
    }
    if (team.enabled && (team.size < 2 || team.size > 4)) {
      errors.add('team size must be between 2 and 4');
    }
    if (wager.enabled && wager.min < 1) {
      errors.add('wager.min must be at least 1');
    }
    if (wager.enabled && wager.min > wager.max) {
      errors.add('wager.min must be <= wager.max');
    }
    if (party.enabled) {
      if (timer.kind != TimerKind.perItem) errors.add('party requires a per-item timer');
      if (wager.enabled) errors.add('party is incompatible with wager');
      if (buzzer.enabled) errors.add('party is incompatible with buzzer');
      if (bingo.enabled) errors.add('party is incompatible with bingo');
      if (team.enabled) errors.add('party is incompatible with team');
      if (suddenDeath) errors.add('party is incompatible with suddenDeath');
      if (minefield.enabled) errors.add('party is incompatible with minefield');
    }
    return errors;
  }
}

T _enumFrom<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is! String) return fallback;
  for (final v in values) {
    if (v.name == raw) return v;
  }
  return fallback;
}

int _intFrom(Object? raw, int fallback) => raw is num ? raw.toInt() : fallback;

double _doubleFrom(Object? raw, double fallback) => raw is num ? raw.toDouble() : fallback;

bool _boolFrom(Object? raw, bool fallback) => raw is bool ? raw : fallback;
