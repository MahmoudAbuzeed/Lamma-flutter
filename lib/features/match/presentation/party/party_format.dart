import '../../../../core/l10n/l10n.dart';
import '../../../play/domain/answer_payload.dart';
import '../../../quiz/domain/quiz_detail.dart';
import '../../../quiz/domain/quiz_document.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';

/// The screens a party moves through; one per row of the game's flow.
enum PartyStage {
  loading,
  starting,
  intro,
  answering,
  waiting,
  judging,
  scores,
  vote,
  stake,
  stakes,
  winner,
  paused,
  aborted,
}

/// Which screen a player is on. A player stays on [PartyStage.answering]
/// while their answer is in flight, so a refused value leaves what they typed.
PartyStage partyStageOf(LiveMatchState m) {
  if (m.rules == null && m.started == null) return PartyStage.loading;
  return switch (m.phaseKind) {
    MatchPhase.starting => PartyStage.starting,
    MatchPhase.roundIntro => PartyStage.intro,
    MatchPhase.question =>
      m.canAnswer || m.answerStatus == 'sending' ? PartyStage.answering : PartyStage.waiting,
    MatchPhase.locked => PartyStage.waiting,
    MatchPhase.reveal => PartyStage.judging,
    MatchPhase.leaderboard => PartyStage.scores,
    MatchPhase.finaleVote => PartyStage.vote,
    MatchPhase.finaleWager => m.finale?.wagers == null ? PartyStage.stake : PartyStage.stakes,
    MatchPhase.podium || MatchPhase.ended => PartyStage.winner,
    MatchPhase.paused => PartyStage.paused,
    MatchPhase.aborted => PartyStage.aborted,
    // Aflam and the board games have their own screens; a party never meets these.
    MatchPhase.aflamPick ||
    MatchPhase.aflamAct ||
    MatchPhase.aflamResult ||
    MatchPhase.boardPlay ||
    MatchPhase.boardResult ||
    MatchPhase.unknown => PartyStage.loading,
  };
}

String difficultyLabel(L10n l10n, String? wire) => switch (wire) {
  'EASY' => l10n.difficultyEasy,
  'HARD' => l10n.difficultyHard,
  'EXPERT' => l10n.difficultyExpert,
  _ => l10n.difficultyMedium,
};

/// The picture of a prompt or an option, from the item's preload manifest.
String? matchMediaUrl(MatchItem? item, String? mediaId) => matchPreload(item, mediaId)?.mediaLink;

/// The preload entry of one media reference of a live item.
PreloadEntry? matchPreload(MatchItem? item, String? mediaId) {
  if (mediaId == null) return null;
  for (final p in item?.preload ?? const <PreloadEntry>[]) {
    if (p.id == mediaId || p.assetId == mediaId) return p;
  }
  return null;
}

/// The picture a live item shows with its question: the prompt's, else the
/// item's own (a slideshow slide).
String? matchPictureId(MatchItem item) => item.item.prompt.mediaId ?? item.item.mediaId;

/// The correct answer as one line of text.
String revealText(MatchItem? item, MatchReveal? reveal) {
  final r = reveal?.correct;
  if (r == null) return '';
  String? option(String? id) {
    if (id == null) return null;
    for (final o in [...?item?.item.input.options, ...?item?.pool]) {
      if (o.id == id) return o.text;
    }
    return null;
  }

  String? region(String? id) {
    if (id == null) return null;
    for (final x in item?.regions ?? const <Region>[]) {
      if (x.id == id) return x.label;
    }
    return option(id);
  }

  return r.text ??
      option(r.optionId) ??
      r.value?.toString() ??
      region(r.regionId) ??
      r.regionId ??
      r.emoji ??
      r.pointText ??
      '';
}

/// A player's answer as text, or null when they sent nothing.
String? describeAnswer(MatchItem? item, Map<String, dynamic>? raw) {
  if (raw == null) return null;
  final payload = AnswerPayload.fromJson(raw);
  String? option(String id) {
    for (final o in [...?item?.item.input.options, ...?item?.pool]) {
      if (o.id == id) return o.text;
    }
    return null;
  }

  String? region(String id) {
    for (final r in item?.regions ?? const <Region>[]) {
      if (r.id == id) return r.label;
    }
    return option(id);
  }

  return switch (payload) {
    TextAnswer(:final text) => text,
    OptionAnswer(:final optionId) => option(optionId) ?? optionId,
    TrueFalseAnswer(:final value) => value ? '✓' : '✗',
    RegionAnswer(:final regionId) => region(regionId) ?? regionId,
    OrderAnswer(:final order) => order.map((id) => option(id) ?? id).join(' · '),
    BucketsAnswer(:final assignments) => '${assignments.length}',
    PointAnswer(:final lat, :final lng) => '${lat.toStringAsFixed(1)}, ${lng.toStringAsFixed(1)}',
    EmojiAnswer(:final emoji) => emoji,
    SliderAnswer(:final value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1),
    null => null,
  };
}

/// Places as a table shows them: players level on points share a place.
int placeOf(List<Standing> standings, Standing s) =>
    1 + standings.where((o) => o.score > s.score).length;

/// Highest score first; the order the server gave breaks a tie.
List<Standing> ranked(List<Standing> standings) {
  final indexed = standings.indexed.toList()
    ..sort((a, b) {
      final byScore = b.$2.score.compareTo(a.$2.score);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}
