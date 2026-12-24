import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/media/media_url.dart';
import 'bank.dart';
import 'mode.dart';
import 'quiz_card.dart';
import 'quiz_document.dart';
import 'quiz_enums.dart';

part 'quiz_detail.freezed.dart';
part 'quiz_detail.g.dart';

/// `GET /quizzes/:id`: the card plus the sanitized document, salted answer
/// keys, compatible modes, personal bests and resolved media.
///
/// For a topic ([QuizCard.isBank]) the document holds only the round the server dealt this
/// player, never the pool, and [bank] says where they stand; a finished topic has no
/// document at all. Neither has a premium pack the player's plan does not open ([locked]).
class QuizDetail {
  const QuizDetail({
    required this.card,
    this.doc,
    this.answerKeys,
    this.modes = const [],
    this.myBest = const [],
    this.preload = const [],
    this.bank,
    this.locked = false,
  });

  factory QuizDetail.fromJson(Map<String, dynamic> json) {
    final keys = json['answerKeys'];
    final bank = json['bank'];
    return QuizDetail(
      card: QuizCard.fromJson(json),
      doc: json['doc'] == null ? null : QuizDocument.fromJson(json['doc'] as Map<String, dynamic>),
      answerKeys: keys is Map<String, dynamic> ? AnswerKeys.fromJson(keys) : null,
      modes: (json['modes'] as List<dynamic>? ?? const [])
          .map((e) => Mode.fromJson(e as Map<String, dynamic>))
          .toList(),
      myBest: (json['myBest'] as List<dynamic>? ?? const [])
          .map((e) => MyBest.fromJson(e as Map<String, dynamic>))
          .toList(),
      preload: (json['preload'] as List<dynamic>? ?? const [])
          .map((e) => PreloadEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      bank: bank is Map<String, dynamic> ? BankState.fromJson(bank) : null,
      locked: json['locked'] == true,
    );
  }

  final QuizCard card;
  final QuizDocument? doc;
  final AnswerKeys? answerKeys;
  final List<Mode> modes;
  final List<MyBest> myBest;
  final List<PreloadEntry> preload;
  final BankState? bank;

  /// A premium pack this player's plan does not open: the card is here, and nothing a
  /// play could be made of (no document, keys, best scores or round).
  final bool locked;

  String get id => card.id;

  /// Whether choosing between choices and typing means anything here: some question has
  /// choices that are all words. Without the document (a premium pack) it is taken to.
  bool get asksWords =>
      doc?.items.any(typableChoices) ??
      (card.format == QuizFormat.multipleChoice || card.format == QuizFormat.classic);

  /// Whether some question stays as it is when the player picks typing.
  bool get keepsChoices =>
      doc?.items.any((i) => !i.input.kind.isText && !typableChoices(i)) ?? false;

  /// A topic with no round left for this player.
  bool get topicFinished => bank?.finished ?? false;

  MyBest? bestFor(String modeId) {
    for (final b in myBest) {
      if (b.modeId == modeId) return b;
    }
    return null;
  }

  /// Resolved URL for a document media id (by preload `id` or `assetId`).
  PreloadEntry? preloadFor(String? mediaId) {
    if (mediaId == null) return null;
    final ref = doc?.mediaById(mediaId);
    for (final p in preload) {
      if (p.id == mediaId || (ref != null && (p.id == ref.assetId || p.assetId == ref.assetId))) {
        return p;
      }
    }
    return null;
  }

  Mode? modeByRef(String ref) {
    for (final m in modes) {
      if (m.id == ref || m.slug == ref) return m;
    }
    return null;
  }

  /// The mode this is played alone in: [picked] when it can be, else the quiz's own.
  Mode? soloMode([Mode? picked]) {
    for (final m in [picked, defaultMode, ...modes]) {
      if (m != null && !m.isRoomOnly) return m;
    }
    return null;
  }

  Mode? get defaultMode => modes.isEmpty
      ? null
      : (modes.cast<Mode?>().firstWhere(
          (m) => m!.id == card.defaultModeId,
          orElse: () => modes.first,
        ));
}

/// A premium pack asked for by a plan that does not open it. The server answers such a
/// pack without a document, and the play has its own screen for it.
class PremiumLocked implements Exception {
  const PremiumLocked();

  @override
  String toString() => 'PremiumLocked';
}

@freezed
abstract class MyBest with _$MyBest {
  const factory MyBest({required String modeId, @Default(0) int bestScore, int? bestTimeMs}) =
      _MyBest;

  factory MyBest.fromJson(Map<String, dynamic> json) => _$MyBestFromJson(json);
}

/// Resolved media: `{ id, assetId, kind, status, url, variants, width, height, durationMs, attribution }`.
@freezed
abstract class PreloadEntry with _$PreloadEntry {
  const factory PreloadEntry({
    required String id,
    String? assetId,
    String? kind,
    String? status,
    String? url,
    Map<String, String>? variants,
    int? width,
    int? height,
    int? durationMs,

    /// The credit a picture's licence asks for, shown beside it; null when none.
    String? attribution,
  }) = _PreloadEntry;

  const PreloadEntry._();

  factory PreloadEntry.fromJson(Map<String, dynamic> json) => _$PreloadEntryFromJson(json);

  /// Best image URL for a target width (variants are 1600, 800, thumb).
  String? imageUrl({int targetWidth = 800}) {
    final v = variants;
    if (v != null) {
      if (targetWidth > 800 && v['1600'] != null) return v['1600'];
      if (v['800'] != null) return v['800'];
      if (v['thumb'] != null) return v['thumb'];
    }
    return url;
  }

  /// What to show or play: a picture as `NetPicture` takes it, or a sound's address.
  String? get mediaLink => kind == null || kind == 'image'
      ? pictureLink(imageUrl(), assetId: assetId)
      : resolveMediaUrl(audioUrl);

  String? get thumbPicture => pictureLink(thumbUrl, assetId: assetId);

  String? get thumbUrl => variants?['thumb'] ?? url;

  String? get audioUrl => variants?['aac'] ?? url;
}
