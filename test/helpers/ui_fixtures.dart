import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/social/domain/social_models.dart';

import 'fixtures.dart';

QuizCard quiz(String id, {String? title, String? status}) => QuizCard(
  id: id,
  title: title ?? 'Quiz $id',
  format: QuizFormat.classic,
  plays: 42,
  estimatedSeconds: 120,
  status: status,
);

final feedFixture = DiscoverFeed(
  featured: [
    quiz('f1', title: 'Capitals of Africa'),
    quiz('f2'),
  ],
  popular: [quiz('p1')],
  newest: [quiz('n1')],
  forYou: [quiz('y1', title: 'Egyptian films')],
);

const categoriesFixture = [
  Category(id: 'c1', slug: 'geo', name: 'Geography', icon: '🌍'),
  Category(id: 'c2', slug: 'film', name: 'Film', icon: '🎬'),
];

final dailyFixture = Daily(
  quiz: quiz('d1', title: 'Today in history'),
  missions: const [
    Mission(id: 'm1', slug: 'play-3', title: 'Play 3 quizzes', rule: {'count': 3}, progress: 1),
  ],
);

const progressFixture = Progress(
  xp: 1200,
  coins: 45,
  streak: Streak(currentStreak: 4, playedToday: true),
  badges: [Badge(slug: 'first-play', name: 'First play', level: 1)],
  badgeCount: 1,
  badgeTotal: 140,
);

HistoryPage historyFixture() => (
  page: Paged(
    items: [
      PlayHistoryEntry(
        id: 'h1',
        quiz: quiz('r1', title: 'Recently played'),
      ),
      PlayHistoryEntry(
        id: 'h2',
        quiz: quiz('r1', title: 'Recently played'),
      ),
    ],
  ),
  fromCache: false,
);

const roomsFixture = [RoomSummary(id: 'room1', code: 'ABCD', title: 'Friday night', members: 3)];

const friendsFixture = [
  Friend(
    id: 'f1',
    name: 'Omar',
    presence: Presence(status: 'online'),
  ),
  Friend(id: 'f2', name: 'Salma'),
];

const requestsFixture = FriendRequests(
  incoming: [
    FriendRequest(id: 'q1', from: {'id': 'u9', 'name': 'Hana'}),
  ],
);

/// The official solo modes as `GET /modes` returns them, for Home's mode rail.
final List<Mode> officialModesFixture = [
  officialMode('classic'),
  officialMode('speed-run'),
  officialMode(
    'minefield',
    rules: {
      'minefield': {'enabled': true, 'lives': 3},
    },
  ),
  officialMode('sudden-death'),
  officialMode('wager-party'),
  officialMode('forced-order'),
];
