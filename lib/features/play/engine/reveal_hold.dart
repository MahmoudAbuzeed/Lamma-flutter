import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reveal_hold.g.dart';

/// What happens between an answer and the next question. A paged quiz [waits] for the
/// player's «كمّل», so the verdict, the right answer and the fact can be read; the clock
/// stands still meanwhile. Where nothing waits (a map prompt, which has no such button) the
/// engine holds for a beat and moves on by itself; a quiz-level clock keeps ticking through
/// that hold, so it gets a shorter one. [fatal] covers an answer that ends such a play
/// (eliminated, sudden death, bingo).
class RevealHoldPolicy {
  const RevealHoldPolicy({
    this.waits = true,
    this.paged = const Duration(milliseconds: 650),
    this.quizTimer = const Duration(milliseconds: 550),
    this.fatal = const Duration(milliseconds: 900),
  });

  /// No hold at all: the engine moves on in the same call, for tests.
  static const none = RevealHoldPolicy(
    waits: false,
    paged: Duration.zero,
    quizTimer: Duration.zero,
    fatal: Duration.zero,
  );

  /// A paged quiz stays on an answered question until the player moves on.
  final bool waits;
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
