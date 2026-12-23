import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/game_event.dart';
import 'package:lamma/features/push/notify_banner.dart';
import 'package:lamma/features/social/data/head_to_head_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/head_to_head.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/features/social/presentation/friends_screen.dart';
import 'package:lamma/features/social/presentation/head_to_head_list_screen.dart';
import 'package:lamma/features/social/presentation/head_to_head_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _SocialRepository extends Mock implements SocialRepository;

/// The record with Omar (u2) as the server words it for me (handoff 12.2).
Map<String, dynamic> _pair({
  int wins = 5,
  int losses = 3,
  int draws = 0,
  int together = 1,
  Map<String, dynamic>? reset,
  String? since,
  int resets = 0,
}) => {
  'user': {'id': 'u2', 'name': 'Omar', 'username': 'omar', 'avatarUrl': null, 'xp': 1240},
  'record': {
    'played': wins + losses + draws + together,
    'wins': wins,
    'losses': losses,
    'draws': draws,
    'together': together,
    'lastPlayedAt': wins + losses + draws + together == 0 ? null : '2026-12-22T19:04:11.512Z',
  },
  'since': since,
  'resets': resets,
  'reset': reset,
};

Map<String, dynamic> _asked({required bool byMe}) => {
  'requestedBy': byMe ? 'u1' : 'u2',
  'byMe': byMe,
  'requestedAt': '2026-12-23T08:00:00.000Z',
  'expiresAt': '2026-12-30T08:00:00.000Z',
};

const _zeros = (wins: 0, losses: 0, draws: 0, together: 0);

Map<String, dynamic> _game(
  String id,
  String outcome, {
  int mine = 300,
  int theirs = 100,
  int? myTeam,
  int? theirTeam,
  Map<String, dynamic>? quiz = const {'id': 'q1', 'title': 'Cairo street food'},
}) => {
  'matchId': id,
  'endedAt': '2026-12-22T19:04:11.512Z',
  'kind': 'ROOM',
  'outcome': outcome,
  'mode': {'id': 'm1', 'slug': 'classic', 'name': 'Classic'},
  'quiz': quiz,
  'me': {'score': mine, 'rank': 1, 'team': myTeam},
  'them': {'score': theirs, 'rank': 2, 'team': theirTeam},
  'players': 2,
};

/// The server's side of one pair: what it holds, and what each call does to it.
class _Repo implements HeadToHeadRepository {
  _Repo(this.pair, {this.played = const [], this.others = const []});

  Map<String, dynamic> pair;
  List<Map<String, dynamic>> played;
  final List<Map<String, dynamic>> others;
  final calls = <String>[];
  StateError? refusal;

  @override
  Future<HeadToHead> get(String userId) async => HeadToHead.fromJson(pair);

  @override
  Future<List<HeadToHead>> list() async => [pair, ...others].map(HeadToHead.fromJson).toList();

  @override
  Future<Paged<HeadToHeadGame>> games(String userId, {String? cursor}) async {
    calls.add('games');
    return Paged(items: played.map(HeadToHeadGame.fromJson).toList());
  }

  @override
  Future<HeadToHead> agreeToReset(String userId) async {
    calls.add('agree');
    if (refusal != null) throw refusal!;
    final waiting = pair['reset'] as Map<String, dynamic>?;
    if (waiting != null && waiting['byMe'] == false) {
      pair = _pair(
        wins: _zeros.wins,
        losses: _zeros.losses,
        draws: _zeros.draws,
        together: _zeros.together,
        since: '2026-12-23T09:00:00.000Z',
        resets: 1,
      );
      played = const [];
    } else {
      pair = {...pair, 'reset': _asked(byMe: true)};
    }
    return HeadToHead.fromJson(pair);
  }

  @override
  Future<HeadToHead> dropReset(String userId) async {
    calls.add('drop');
    pair = {...pair, 'reset': null};
    return HeadToHead.fromJson(pair);
  }
}

void main() {
  Future<NavLog> open(
    WidgetTester tester,
    _Repo repo, {
    Locale locale = en,
    FakeGameSocket? socket,
  }) => pumpScreen(
    tester,
    const HeadToHeadScreen(userId: 'u2'),
    locale: locale,
    socket: socket,
    overrides: [headToHeadRepositoryProvider.overrideWithValue(repo)],
  );

  group('the models', () {
    test('read the record, a waiting reset and a game as the server sends them', () {
      final h = HeadToHead.fromJson(
        _pair(reset: _asked(byMe: false), since: '2026-11-30T21:15:02.000Z', resets: 1),
      );
      expect(h.user.name, 'Omar');
      expect((h.record.played, h.record.wins, h.record.losses, h.record.together), (9, 5, 3, 1));
      expect(h.since, DateTime.utc(2026, 11, 30, 21, 15, 2));
      expect(h.asksMe, isTrue);
      expect(h.waitsForThem, isFalse);
      expect(HeadToHead.fromJson(_pair(reset: _asked(byMe: true))).waitsForThem, isTrue);

      final g = HeadToHeadGame.fromJson(_game('m1', 'WIN'));
      expect(g.result, HeadToHeadOutcome.win);
      expect((g.title, g.modeName), ('Cairo street food', 'Classic'));
      // A game with no quiz is named by its mode; an outcome from a later server is no win.
      final aflam = HeadToHeadGame.fromJson(_game('m2', 'FORFEIT', quiz: null));
      expect(
        (aflam.title, aflam.modeName, aflam.result),
        ('Classic', null, HeadToHeadOutcome.other),
      );
    });

    test('the socket event names the player who acted', () {
      final e = parseGameEvent('social:head_to_head_reset', {
        'status': 'REQUESTED',
        'headToHead': _pair(reset: _asked(byMe: false)),
        'serverNow': 1,
      });
      expect(e, isA<HeadToHeadResetEvent>());
      expect(((e as HeadToHeadResetEvent).status, e.userId), ('REQUESTED', 'u2'));
    });

    test('a reset notification opens the record with that player', () {
      expect(
        notifyPath('head_to_head_reset_request', {'userId': 'u2'}),
        Routes.headToHeadWith('u2'),
      );
      expect(notifyPath('head_to_head_reset_done', {'userId': 'u2'}), '/head-to-head/u2');
      expect(notifyPath('head_to_head_reset_done', const {}), isNull);
    });
  });

  group('the record with one player', () {
    testWidgets('shows the score, mine first, and the games behind it', (tester) async {
      final repo = _Repo(
        _pair(draws: 2, since: '2026-11-30T21:15:02.000Z'),
        played: [
          _game('m1', 'WIN'),
          _game('m2', 'LOSS', mine: 80, theirs: 120),
          _game('m3', 'TOGETHER', mine: 0, theirs: 0, myTeam: 0, theirTeam: 0),
        ],
      );
      await open(tester, repo);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Omar'), findsOneWidget);
      final mine = tester.getCenter(find.text('5')).dx;
      final theirs = tester.getCenter(find.text('3')).dx;
      expect(mine, lessThan(theirs));
      expect(tester.getCenter(find.text('You')).dx, lessThan(mine));
      expect(find.text('11 games · 2 draws · 1 on the same team'), findsOneWidget);
      expect(find.text('Counting since Nov 30, 2026'), findsOneWidget);

      expect(find.textContaining('Won · '), findsOneWidget);
      expect(find.textContaining('Lost · '), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      // A team game has no points of a player's own.
      expect(find.textContaining('Same team · '), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(
        tester.widgetList<GlassPane>(find.byType(GlassPane)).where((p) => p.hero),
        hasLength(1),
      );
      expectNoEmojiText(tester);
    });

    testWidgets('in Arabic my side is on the right', (tester) async {
      await open(tester, _Repo(_pair(), played: [_game('m1', 'WIN')]), locale: arEG);
      expect(tester.getCenter(find.text('5')).dx, greaterThan(tester.getCenter(find.text('3')).dx));
      expect(find.text('إنت'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no game between us there is a line saying so and nothing to reset', (
      tester,
    ) async {
      await open(tester, _Repo(_pair(wins: 0, losses: 0, together: 0)));
      expect(find.text('No games yet'), findsOneWidget);
      expect(find.textContaining('No games between you yet'), findsOneWidget);
      expect(find.text('Reset the score'), findsNothing);
    });

    testWidgets('I ask for a reset, it waits for the other player, and I can take it back', (
      tester,
    ) async {
      final repo = _Repo(_pair(), played: [_game('m1', 'WIN')]);
      await open(tester, repo);
      await tester.tap(find.text('Reset the score'));
      await settle(tester);
      expect(find.text('Reset the score with Omar?'), findsOneWidget);
      expect(find.textContaining('only when Omar agrees too'), findsOneWidget);
      // Backing out asks for nothing.
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(repo.calls, isNot(contains('agree')));

      await tester.tap(find.text('Reset the score'));
      await settle(tester);
      await tester.tap(find.text('Ask to reset'));
      await settle(tester);
      expect(repo.calls.where((c) => c == 'agree'), hasLength(1));
      expect(find.text('Waiting for Omar to agree to the reset'), findsOneWidget);
      expect(find.text('Reset the score'), findsNothing);
      // Nothing is reset by one yes.
      expect(find.text('5'), findsOneWidget);

      await tester.tap(find.text('Take it back'));
      await settle(tester);
      expect(repo.calls, contains('drop'));
      expect(find.text('Reset the score'), findsOneWidget);
    });

    testWidgets('the other player asked: agreeing resets it for both', (tester) async {
      final repo = _Repo(_pair(reset: _asked(byMe: false)), played: [_game('m1', 'WIN')]);
      await open(tester, repo);
      expect(find.text('Omar wants to reset the score'), findsOneWidget);
      expect(find.text('Reset the score'), findsNothing);

      await tester.tap(find.widgetWithText(LammaButton, 'Agree'));
      await settle(tester);
      expect(repo.calls.where((c) => c == 'agree'), hasLength(1));
      expect(find.text('Omar wants to reset the score'), findsNothing);
      expect(find.text('0'), findsNWidgets(2));
      expect(find.text('The score is reset'), findsOneWidget);
      // The games from before the reset are gone with it.
      expect(find.textContaining('Won · '), findsNothing);
      expect(find.textContaining('No games between you yet'), findsOneWidget);
    });

    testWidgets('the other player asked: saying no keeps the score', (tester) async {
      final repo = _Repo(_pair(reset: _asked(byMe: false)), played: [_game('m1', 'WIN')]);
      await open(tester, repo);
      await tester.tap(find.widgetWithText(LammaButton, 'Decline'));
      await settle(tester);
      expect(repo.calls, contains('drop'));
      expect(find.text('Omar wants to reset the score'), findsNothing);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Reset the score'), findsOneWidget);
    });

    testWidgets('their answer arrives while the record is open', (tester) async {
      final socket = FakeGameSocket();
      addTearDown(socket.closeEvents);
      final repo = _Repo(_pair(reset: _asked(byMe: true)), played: [_game('m1', 'WIN')]);
      await open(tester, repo, socket: socket);
      expect(find.text('Waiting for Omar to agree to the reset'), findsOneWidget);

      // Someone else's reset is not this screen's.
      socket.push('social:head_to_head_reset', {
        'status': 'DECLINED',
        'headToHead': {
          ..._pair(),
          'user': {'id': 'u9', 'name': 'Salma'},
        },
      });
      await settle(tester);
      expect(find.text('Waiting for Omar to agree to the reset'), findsOneWidget);
      expect(find.textContaining('said no'), findsNothing);

      socket.push('social:head_to_head_reset', {'status': 'DECLINED', 'headToHead': _pair()});
      await settle(tester);
      expect(find.text('Omar said no to the reset'), findsOneWidget);
      expect(find.text('Reset the score'), findsOneWidget);

      repo
        ..pair = _pair(wins: 0, losses: 0, together: 0, resets: 1)
        ..played = const [];
      socket.push('social:head_to_head_reset', {'status': 'RESET', 'headToHead': repo.pair});
      await settle(tester);
      expect(find.text('0'), findsNWidgets(2));
      expect(find.textContaining('Won · '), findsNothing);
    });

    testWidgets('a refusal from the server is said, and nothing changes', (tester) async {
      final repo = _Repo(_pair(), played: [_game('m1', 'WIN')])..refusal = StateError('refused');
      await open(tester, repo);
      await tester.tap(find.text('Reset the score'));
      await settle(tester);
      await tester.tap(find.text('Ask to reset'));
      await settle(tester);
      expect(find.text('Reset the score'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    });
  });

  group('everyone I have a score with', () {
    testWidgets('lists them with the score and who waits for an answer, and opens one', (
      tester,
    ) async {
      final repo = _Repo(
        _pair(reset: _asked(byMe: false)),
        others: [
          {
            ..._pair(wins: 1, losses: 4, together: 0),
            'user': {'id': 'u3', 'name': 'Salma'},
          },
        ],
      );
      final nav = await pumpScreen(
        tester,
        const HeadToHeadListScreen(),
        overrides: [headToHeadRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.text('Omar'), findsOneWidget);
      expect(find.text('Wants to reset the score'), findsOneWidget);
      expect(find.text('Salma'), findsOneWidget);
      expect(find.text('5 games'), findsOneWidget);
      await tester.tap(find.text('Salma'));
      await settle(tester);
      expect(nav, [Routes.headToHeadWith('u3')]);
      expectNoEmojiText(tester);
    });

    testWidgets('says so when there is none', (tester) async {
      await pumpScreen(
        tester,
        const HeadToHeadListScreen(),
        overrides: [headToHeadRepositoryProvider.overrideWithValue(_Empty())],
      );
      expect(find.text('No scores yet'), findsOneWidget);
    });
  });

  group('from the friends list', () {
    Future<NavLog> friends(WidgetTester tester) => pumpScreen(
      tester,
      const FriendsScreen(),
      overrides: [
        friendsProvider.overrideWith((ref) async => const [Friend(id: 'u2', name: 'Omar')]),
        friendRequestsProvider.overrideWith((ref) async => const FriendRequests()),
        socialRepositoryProvider.overrideWithValue(_SocialRepository()),
      ],
    );

    testWidgets('a friend’s row opens the score with them', (tester) async {
      final nav = await friends(tester);
      await tester.tap(find.text('Omar'));
      await settle(tester);
      expect(nav, [Routes.headToHeadWith('u2')]);
    });

    testWidgets('everyone I have a score with is one tap away', (tester) async {
      final nav = await friends(tester);
      await tester.tap(find.byTooltip('Head to head'));
      await settle(tester);
      expect(nav, [Routes.headToHead]);
    });
  });
}

class _Empty extends _Repo {
  _Empty() : super(const {});

  @override
  Future<List<HeadToHead>> list() async => const [];
}
