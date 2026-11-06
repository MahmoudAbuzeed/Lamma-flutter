import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reveal_hold.g.dart';

/// How long the engine holds on an answered question before moving on, so the player sees
/// the verdict, the right answer and Nour's reaction. Paged formats only; a quiz-level clock
/// keeps ticking through the hold, so it gets a shorter one. [fatal] covers an answer that
/// ends the play (eliminated, sudden death, bingo).
class RevealHoldPolicy {
  const RevealHoldPolicy({
    this.paged = const Duration(milliseconds: 650),
    this.quizTimer = const Duration(milliseconds: 350),
    this.fatal = const Duration(milliseconds: 900),
  });

  /// No hold at all: today's synchronous behaviour, for tests.
  static const none = RevealHoldPolicy(
    paged: Duration.zero,
    quizTimer: Duration.zero,
    fatal: Duration.zero,
  );

  final Duration paged;
  final Duration quizTimer;
  final Duration fatal;

  Duration holdFor(ModeRules rules, {required bool paged}) {
    if (!paged) return Duration.zero;
    return rules.timer.kind == TimerKind.quiz ? quizTimer : this.paged;
  }
}

@Riverpod(keepAlive: true)
RevealHoldPolicy revealHoldPolicy(Ref ref) => const RevealHoldPolicy();
