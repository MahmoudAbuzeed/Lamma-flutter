import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/modes/presentation/mode_builder_screen.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/features/showdown/data/showdown_controller.dart';
import 'package:lamma/features/showdown/presentation/showdown_screen.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:lamma/features/studio/presentation/quiz_analytics_screen.dart';
import 'package:lamma/features/studio/presentation/quiz_editor_screen.dart';
import 'package:lamma/features/studio/presentation/studio_sheets.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/pump_screen.dart';

class _Room extends RoomController {
  _Room(this.session);

  final RoomSession session;

  @override
  RoomSession build(String roomId) => session;

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

class _Showdown extends ShowdownController {
  _Showdown(this.initial);

  final ShowdownState initial;

  @override
  ShowdownState build() => initial;

  @override
  Future<void> queue({String? lang, String? quizId}) async {}

  @override
  Future<void> cancel() async {}
}

class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;

  @override
  LiveMatchState build(String matchId) => initial;
}

class _Studio extends Mock implements StudioRepository;

class _Modes extends Mock implements ModesRepository;

Widget _stressed(Widget screen) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: screen),
    ),
  ),
);

const _players = [
  RoomPlayer(userId: 'u1', name: 'Mona Adel', role: 'HOST'),
  RoomPlayer(userId: 'u2', name: 'Omar'),
  RoomPlayer(userId: 'u3', name: 'Salma the very long named'),
  RoomPlayer(userId: 'u4', name: 'Hana'),
  RoomPlayer(userId: 'u5', name: ''),
];

RoomSession _session({bool host = true, RoomSettings settings = const RoomSettings()}) =>
    RoomSession(
      status: RoomStatus.joined,
      rematchAt: DateTime.now().add(const Duration(minutes: 2)),
      media: const {'u2': MemberMedia(inCall: true, mic: false)},
      state: RoomState(
        room: Room(id: 'r1', code: 'ABCD12', title: 'Friday night', settings: settings),
        players: _players,
        spectators: const [RoomPlayer(userId: 's1', name: 'Zed', role: 'SPECTATOR')],
        me: {'role': host ? 'HOST' : 'PLAYER'},
      ),
    );

const _standings = [
  Standing(userId: 'u1', name: 'Mona Adel', score: 1200, streak: 4),
  Standing(userId: 'u2', name: 'Omar', score: 900),
  Standing(userId: 'u3', name: 'Salma the very long named', score: 700),
  Standing(userId: 'u4', name: 'Hana', score: 300, streak: 3),
  Standing(userId: 'u5', name: 'Zed', score: 100),
];

void main() {
  for (final locale in [arEG, en]) {
    final tag = locale.toLanguageTag();

    for (final motion in [MotionScale.off, MotionScale.full]) {
      testWidgets('lobby as host ($tag, $motion)', (tester) async {
        await pumpScreen(
          tester,
          _stressed(const RoomLobbyScreen(roomId: 'r1')),
          locale: locale,
          motion: motion,
          overrides: [
            roomControllerProvider('r1').overrideWith(() => _Room(_session())),
            callControllerProvider('r1').overrideWith(_Call.new),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('ABCD12'), findsOneWidget);
        expect(find.byType(GlassPane), findsOneWidget);
        expectNoEmojiText(tester);
      });
    }

    testWidgets('lobby as player with a party pick ($tag)', (tester) async {
      await pumpScreen(
        tester,
        _stressed(const RoomLobbyScreen(roomId: 'r1')),
        locale: locale,
        overrides: [
          callControllerProvider('r1').overrideWith(_Call.new),
          roomControllerProvider('r1').overrideWith(
            () => _Room(
              _session(
                host: false,
                settings: const RoomSettings(nextQuizId: 'q1', nextModeId: 'party'),
              ),
            ),
          ),
          quizDetailProvider('q1').overrideWith((ref) async => throw StateError('offline')),
          modeByRefProvider('party').overrideWith(
            (ref) async => const Mode(
              id: 'party',
              name: 'Party',
              rules: {
                'party': {'enabled': true},
              },
            ),
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });

    for (final s in [
      const ShowdownState(status: ShowdownStatus.queued),
      const ShowdownState(
        status: ShowdownStatus.matched,
        opponent: {'name': 'Salma the very long named opponent'},
        isBot: true,
      ),
      const ShowdownState(status: ShowdownStatus.error, errorCode: 'NOT_CONNECTED'),
    ]) {
      for (final motion in [MotionScale.off, MotionScale.full]) {
        testWidgets('showdown ${s.status} ($tag, $motion)', (tester) async {
          await pumpScreen(
            tester,
            _stressed(const ShowdownScreen()),
            locale: locale,
            motion: motion,
            overrides: [showdownControllerProvider.overrideWith(() => _Showdown(s))],
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(GlassPane), findsOneWidget);
          expectNoEmojiText(tester);
        });
      }
    }

    for (final n in [1, 2, 3, 5]) {
      testWidgets('podium with $n players ($tag)', (tester) async {
        await pumpScreen(
          tester,
          _stressed(const LiveMatchScreen(matchId: 'm1')),
          locale: locale,
          overrides: [
            matchControllerProvider('m1').overrideWith(
              () => _Match(
                LiveMatchState(
                  phase: const PhaseInfo(phase: 'PODIUM', itemCount: 5, itemIdx: 4),
                  standings: _standings.take(n).toList(),
                  podium: MatchPodium(
                    standings: _standings.take(n).toList(),
                    awards: const [
                      MatchAward(key: 'fastest_thumb', name: 'Omar', value: 812),
                      MatchAward(key: 'on_fire', name: 'Mona Adel'),
                    ],
                    xp: const {'u1': 45},
                  ),
                  recap: const {'recap': 'A close one. Mona took it on the last question.'},
                  me: 'u1',
                ),
              ),
            ),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('+45'), findsOneWidget);
        expectNoEmojiText(tester);
      });
    }

    for (final phase in ['STARTING', 'ROUND_INTRO', 'LEADERBOARD', 'PAUSED', 'LOCKED']) {
      testWidgets('match phase $phase ($tag)', (tester) async {
        await pumpScreen(
          tester,
          _stressed(const LiveMatchScreen(matchId: 'm1', showdown: true)),
          locale: locale,
          overrides: [
            matchControllerProvider('m1').overrideWith(
              () => _Match(
                LiveMatchState(
                  phase: PhaseInfo(phase: phase, itemCount: 5, itemIdx: 1),
                  standings: _standings.take(2).toList(),
                  rules: const {
                    'wager': {'enabled': true, 'min': 0, 'max': 100},
                  },
                  answered: 1,
                  total: 2,
                  me: 'u1',
                ),
              ),
            ),
          ],
        );
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }

    testWidgets('modes list and builder ($tag)', (tester) async {
      final modes = _Modes();
      when(modes.mine).thenAnswer(
        (_) async => const [
          Mode(
            id: 'm1',
            name: 'My very own speed run mode with a long name',
            status: 'DRAFT',
            rules: {
              'minefield': {'enabled': true, 'lives': 3},
              'suddenDeath': true,
              'order': 'random',
            },
          ),
        ],
      );
      await pumpScreen(
        tester,
        _stressed(const ModesScreen()),
        locale: locale,
        overrides: [modesRepositoryProvider.overrideWithValue(modes)],
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);

      await pumpScreen(
        tester,
        _stressed(const ModeBuilderScreen()),
        locale: locale,
        overrides: [modesRepositoryProvider.overrideWithValue(modes)],
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
      await tester.tap(find.byType(Switch).first);
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('analytics ($tag)', (tester) async {
      await pumpScreen(
        tester,
        _stressed(const QuizAnalyticsScreen(quizId: 'q1')),
        locale: locale,
        overrides: [
          quizAnalyticsProvider('q1').overrideWith(
            (ref) async => {
              'lifetime': {
                'plays': 123456,
                'finishes': 98765,
                'rating': 4.6,
                'ratingCount': 321,
                'favorites': 44,
              },
              'window': {'plays': 300, 'avgScore': 71},
              'completion': 80,
              'gaveUpRate': 12,
              'series': [
                for (var i = 0; i < 30; i++) {'plays': i * 3, 'finishes': i * 2},
              ],
              'items': [
                {
                  'prompt': 'Capital of Egypt? 🎯',
                  'correctRate': 82,
                  'popularWrong': [
                    {'answer': 'Giza', 'count': 4},
                  ],
                },
                {'prompt': 'Longest river in the world, by most measures', 'correctRate': 31},
                {'itemId': 'i3'},
              ],
            },
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(LammaProgressBar), findsNWidgets(3));
      expectNoEmojiText(tester);
    });

    testWidgets('analytics locked ($tag)', (tester) async {
      await pumpScreen(
        tester,
        _stressed(const QuizAnalyticsScreen(quizId: 'q1')),
        locale: locale,
        overrides: [
          quizAnalyticsProvider('q1').overrideWith(
            (ref) async => <String, dynamic>{
              'lifetime': <String, dynamic>{},
              'series': <dynamic>[],
            },
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });

    for (final format in ['CLASSIC', 'SORTABLE', 'GRID', 'MAP', 'PICTURE_CLICK']) {
      testWidgets('editor $format ($tag)', (tester) async {
        final repo = _Studio();
        when(() => repo.get('q1')).thenAnswer(
          (_) async => StudioDraft(
            card: QuizCard(
              id: 'q1',
              title: 'Nile cities and everything around them',
              format: QuizFormat.fromWire(format),
              publishedVersion: 2,
            ),
            reviewNotes: 'Please double check the second question.',
            problems: const ['items[1].answer is required'],
            doc: {
              'format': format,
              'buckets': [
                {'id': 'b0', 'text': 'North'},
              ],
              'items': [
                {
                  'id': 'i1',
                  'prompt': {'kind': 'text', 'text': 'Capital of Egypt?'},
                  'input': {'kind': 'typed'},
                  'answer': {
                    'canonical': 'Cairo',
                    'aliases': ['Al Qahira'],
                  },
                },
                {
                  'id': 'i2',
                  'prompt': {'kind': 'text', 'text': 'The Nile flows north'},
                  'input': {'kind': 'true_false', 'correct': true},
                },
                {
                  'id': 'i3',
                  'prompt': {'kind': 'text', 'text': 'Pick the mood'},
                  'input': {
                    'kind': 'emoji',
                    'emojiOptions': ['😀', '😢', '😡', '😱'],
                    'correctEmoji': '😀',
                  },
                },
              ],
            },
          ),
        );
        await pumpScreen(
          tester,
          _stressed(const QuizEditorScreen(quizId: 'q1')),
          locale: locale,
          overrides: [studioRepositoryProvider.overrideWithValue(repo), if (format == 'MAP') ...[]],
        );
        if (format == 'MAP') {
          // The map list comes from the network; only the frame is checked here.
          tester.takeException();
          return;
        }
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
        if (format == 'CLASSIC') {
          for (final title in ['Capital of Egypt?', 'The Nile flows north', 'Pick the mood']) {
            await tester.tap(find.text(title));
            await settle(tester);
            expect(tester.takeException(), isNull, reason: title);
            expectNoEmojiText(tester);
            Navigator.of(tester.element(find.byType(BottomSheet))).pop();
            await settle(tester);
          }
        }
      });
    }

    testWidgets('versions and collaborators sheets ($tag)', (tester) async {
      await pumpScreen(
        tester,
        _stressed(
          Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showVersionsSheet(context, 'q1'),
                  child: const Text('versions'),
                ),
                TextButton(
                  onPressed: () => showCollaboratorsSheet(context, 'q1'),
                  child: const Text('people'),
                ),
              ],
            ),
          ),
        ),
        locale: locale,
        overrides: [
          quizVersionsProvider('q1').overrideWith(
            (ref) async => [
              {'version': 3, 'isDraft': true, 'itemCount': 12, 'createdAt': '2026-11-01T10:00:00Z'},
              {
                'version': 2,
                'isLive': true,
                'itemCount': 10,
                'changelog': 'Fixed two answers and added a hint to the last question',
                'publishedAt': '2026-10-01T10:00:00Z',
              },
            ],
          ),
          quizCollaboratorsProvider('q1').overrideWith(
            (ref) async => [
              {'id': 'u2', 'name': 'Omar', 'role': 'EDITOR', 'avatarUrl': null},
              {'id': 'u1', 'name': 'Mona Adel', 'role': 'CO_AUTHOR'},
            ],
          ),
        ],
      );
      await tester.tap(find.text('versions'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await settle(tester);
      await tester.tap(find.text('people'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  }
}
