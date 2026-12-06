import 'dart:convert';
import 'dart:io';

import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

/// The launch catalogue's categories, as the server seeds them.
const _categories = {
  'geography': ('جغرافيا', '🌍'),
  'science': ('علوم', '🔬'),
  'movies': ('أفلام', '🎬'),
  'history': ('تاريخ', '🏛️'),
  'sports': ('رياضة', '⚽'),
  'food': ('طعام', '🍲'),
  'music': ('موسيقى', '🎵'),
  'just-for-fun': ('للتسلية', '😂'),
  'miscellaneous': ('متنوع', '🎲'),
  'literature': ('أدب', '📚'),
};

/// A catalogue quiz as the feed sends it, without a cover so the category art is drawn.
QuizCard storeQuiz(
  String id,
  String title,
  String category, {
  QuizFormat format = QuizFormat.classic,
  int plays = 0,
  int items = 10,
  Difficulty? difficulty = Difficulty.medium,
}) {
  final (name, icon) = _categories[category]!;
  return QuizCard(
    id: id,
    title: title,
    format: format,
    plays: plays,
    itemCount: items,
    estimatedSeconds: items * 15,
    difficulty: difficulty,
    ratingSum: 46 * 9,
    ratingCount: 46,
    category: TaxonomyRef(id: category, slug: category, name: name, icon: icon),
  );
}

final storeFeed = DiscoverFeed(
  featured: [
    storeQuiz('egyptian-film-quotes', 'مين قال الإفيه ده؟', 'movies', plays: 12840),
    storeQuiz(
      'arab-countries-map',
      'دول الوطن العربي على الخريطة',
      'geography',
      format: QuizFormat.map,
      plays: 9310,
      items: 22,
    ),
    storeQuiz('films-by-emoji', 'أفلام بالإيموجي', 'just-for-fun', plays: 7420),
  ],
  popular: [
    storeQuiz(
      'world-flags',
      'أعلام الدول',
      'geography',
      format: QuizFormat.multipleChoice,
      plays: 15200,
      difficulty: Difficulty.easy,
    ),
    storeQuiz(
      'egyptian-food',
      'أكلات مصرية',
      'food',
      format: QuizFormat.multipleChoice,
      plays: 8120,
      difficulty: Difficulty.easy,
    ),
    storeQuiz('world-cup', 'كأس العالم', 'sports', plays: 6900),
    storeQuiz('complete-the-proverb', 'كمّل المثل', 'literature', plays: 5400),
  ],
  newest: [
    storeQuiz('guess-the-year', 'خمّن السنة', 'history', plays: 2100),
    storeQuiz(
      'space-quiz',
      'الفضاء والكواكب',
      'science',
      format: QuizFormat.multipleChoice,
      plays: 1800,
    ),
  ],
  forYou: [
    storeQuiz('arabic-songs', 'مين بيغني؟', 'music', plays: 4300),
    storeQuiz('egypt-history', 'تاريخ مصر', 'history', plays: 3900),
    storeQuiz('general-knowledge-1', 'معلومات عامة', 'miscellaneous', plays: 11000),
  ],
);

final storeDaily = Daily(
  quiz: storeQuiz('guess-the-year', 'خمّن السنة', 'history', plays: 2100),
  missions: [
    const Mission(
      id: 'm1',
      slug: 'play-3',
      title: 'العب 3 مسابقات',
      rule: {'count': 3},
      progress: 2,
      rewardXp: 50,
      rewardCoins: 20,
    ),
    Mission(
      id: 'm2',
      slug: 'geo-2',
      title: 'خلّص مسابقتين جغرافيا',
      rule: {'count': 2},
      progress: 2,
      rewardXp: 40,
      rewardCoins: 15,
      completedAt: DateTime.utc(2026, 12, 1, 9),
    ),
  ],
);

const storeProgress = Progress(
  xp: 4820,
  coins: 260,
  streak: Streak(currentStreak: 12, playedToday: true),
  badges: [
    Badge(slug: 'first-play', name: 'أول لعبة', level: 1),
    Badge(slug: 'streak-7', name: 'أسبوع كامل', level: 2),
    Badge(slug: 'geography', name: 'رحّالة', level: 3),
  ],
  badgeCount: 17,
  badgeTotal: 140,
);

HistoryPage storeHistory() => (
  page: Paged(
    items: [
      PlayHistoryEntry(
        id: 'h1',
        quiz: storeQuiz(
          'world-flags',
          'أعلام الدول',
          'geography',
          format: QuizFormat.multipleChoice,
        ),
      ),
      PlayHistoryEntry(
        id: 'h2',
        quiz: storeQuiz('egyptian-film-quotes', 'مين قال الإفيه ده؟', 'movies'),
      ),
    ],
  ),
  fromCache: false,
);

const storeRooms = [RoomSummary(id: 'room1', code: 'LMMA', title: 'لمّة الخميس', members: 6)];

const storeFriends = [
  Friend(
    id: 'f1',
    name: 'عمر',
    presence: Presence(status: 'online'),
  ),
  Friend(
    id: 'f2',
    name: 'سلمى',
    presence: Presence(status: 'online'),
  ),
  Friend(id: 'f3', name: 'يوسف'),
  Friend(id: 'f4', name: 'هنا'),
];

const storeRequests = FriendRequests(incoming: []);

/// An official mode with the name the server sends in Egyptian Arabic.
Mode storeMode(String slug) {
  const names = {
    'classic': 'كلاسيك',
    'speed-run': 'سباق سرعة',
    'minefield': 'حقل ألغام',
    'sudden-death': 'الموت المفاجئ',
    'wager-party': 'حفلة رهان',
    'forced-order': 'بالترتيب',
  };
  return Mode(
    id: 'mode-$slug',
    slug: slug,
    name: names[slug]!,
    isOfficial: true,
    rules: switch (slug) {
      'minefield' => {
        'minefield': {'enabled': true, 'lives': 1},
      },
      'sudden-death' => {
        'timer': {'kind': 'perItem', 'seconds': 10},
        'suddenDeath': true,
      },
      'speed-run' => {
        'timer': {'kind': 'perItem', 'seconds': 5},
        'scoring': {
          'speed': {'minFraction': 0.2, 'exponent': 2},
        },
      },
      'forced-order' => {'order': 'forced'},
      'wager-party' => {
        'timer': {'kind': 'perItem', 'seconds': 20},
        'wager': {'enabled': true, 'min': 100, 'max': 1000},
      },
      _ => const {},
    },
  );
}

final storeModes = [
  for (final slug in ['classic', 'speed-run', 'minefield', 'sudden-death', 'wager-party'])
    storeMode(slug),
];

/// The backend checkout's launch catalogue: `../lamma-backend` unless `LAMMA_BACKEND` names
/// another clone.
String get _catalog =>
    '${Platform.environment['LAMMA_BACKEND'] ?? '../lamma-backend'}/content/catalog';

/// A quiz of the launch catalogue (`lamma-backend/content/catalog/<slug>`), shaped like
/// `GET /quizzes/:id`: the sanitized document and salted answer keys.
QuizDetail catalogDetail(
  String slug, {
  String salt = 'store-salt',
  String? layout,
  bool shuffle = false,
}) {
  final file = File('$_catalog/$slug/quiz.json');
  final quiz = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final doc = quiz['doc'] as Map<String, dynamic>;
  final settings = doc['settings'] as Map<String, dynamic>;
  if (layout != null) settings['layout'] = layout;
  settings['shuffleItems'] = shuffle;
  final category = quiz['category'] as String;
  final (name, icon) = _categories[category] ?? ('متنوع', '🎲');
  final card = QuizCard.fromJson({
    'id': slug,
    'title': quiz['title'],
    'description': quiz['description'],
    'lang': quiz['lang'],
    'format': quiz['format'],
    'difficulty': quiz['difficulty'],
    'publishedVersion': 1,
    'itemCount': ((doc['items'] ?? doc['regions'] ?? const []) as List).length,
    'plays': 9310,
    'category': {'id': category, 'slug': category, 'name': name, 'icon': icon},
  });
  return QuizDetail(
    card: card,
    doc: QuizDocument.fromJson(sanitizeDocumentJson(doc)),
    answerKeys: computeAnswerKeys(doc, salt),
    modes: [storeMode('classic')],
  );
}

/// The canonical answers of a catalogue quiz, by item id.
Map<String, String> catalogAnswers(String slug) {
  final file = File('$_catalog/$slug/quiz.json');
  final doc = (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>)['doc'] as Map;
  return {
    for (final i in (doc['items'] ?? const []) as List)
      (i as Map)['id'] as String: ((i['answer'] as Map?)?['canonical'] ?? '') as String,
  };
}
