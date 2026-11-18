/// Pure Dart port of the Lamma backend contracts (`contracts/`):
/// typed-answer normalization and matching, salted answer keys, mode rules
/// and the scoring formula. No Flutter, no I/O: safe on the keystroke path.
library;

export 'src/answer_keys.dart';
export 'src/difficulty.dart';
export 'src/edit_distance.dart';
export 'src/geo.dart';
export 'src/hash.dart';
export 'src/match.dart';
export 'src/mode_rules.dart';
export 'src/normalize.dart';
export 'src/scoring.dart';
export 'src/sha.dart';
export 'src/version.dart';
