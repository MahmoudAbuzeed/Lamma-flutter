import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/utils/cache_for.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../studio/data/studio_repository.dart';

part 'party_packs.g.dart';

/// The formats a party plays in full: a question, then a typed answer or a
/// choice. The others stay solo-only in this app.
const partyFormats = {
  QuizFormat.classic,
  QuizFormat.multipleChoice,
  QuizFormat.slideshow,
  QuizFormat.pictureBox,
};

/// [partyFormats] as the `formats` query of browse and search.
final String partyFormatsQuery = partyFormats.map((f) => f.wire).join(',');

bool playsInParty(QuizFormat format) => partyFormats.contains(format);

/// A pack is one of my quizzes a party can play; [published] ones can be picked.
extension PackCard on QuizCard {
  bool get isPackFormat => format == QuizFormat.classic || format == QuizFormat.multipleChoice;
  bool get published => (publishedVersion ?? 0) > 0 && status != 'DRAFT';
  bool get isPrivate => status == 'PRIVATE';

  /// Only what nobody else can find may be about somebody: a draft or a private pack.
  bool get canBeDressed => isPrivate || (status ?? 'DRAFT') == 'DRAFT';
}

/// My packs: my own quizzes a party can play, last edited first. Follows the
/// studio's list, so a save or publish anywhere refreshes it.
@riverpod
Future<List<QuizCard>> myPacks(Ref ref) async {
  ref.cacheFor(const Duration(seconds: 20));
  final mine = await ref.watch(myDraftsProvider.future);
  return [
    for (final q in mine)
      if (q.isPackFormat && q.status != 'REMOVED') q,
  ];
}
