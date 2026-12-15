import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/aflam/domain/aflam_models.dart';

Map<String, dynamic> _turn(int idx, {int team = 0, String actor = 'u1'}) => {
  'turnIdx': idx,
  'team': team,
  'actorUserId': actor,
  'pickingTeam': 1 - team,
  'scores': [0, 0],
  'targetScore': 5,
};

void main() {
  final started = AflamGame.started(const {
    'firstTeam': 1,
    'targetScore': 5,
    'scores': [0, 0],
  });

  test('a game starts with nobody on stage', () {
    expect(started.firstTeam, 1);
    expect(started.targetScore, 5);
    expect(started.turnIdx, -1);
    expect(started.partOf(me: 'u1', myTeam: 0), AflamPart.watcher);
    // A start with no block still plays to the usual target.
    expect(AflamGame.started(null).targetScore, aflamDefaultTarget);
  });

  test('each player has one part in the turn on stage', () {
    final game = started.onPhase('AFLAM_PICK', _turn(0));
    expect(game.partOf(me: 'u1', myTeam: 0), AflamPart.actor);
    expect(game.partOf(me: 'u2', myTeam: 0), AflamPart.guesser);
    expect(game.partOf(me: 'u3', myTeam: 1), AflamPart.picker);
    expect(game.partOf(me: 'u9', myTeam: null), AflamPart.watcher);
  });

  test('the titles on offer belong to their turn and go when it is named', () {
    var game = started.onPhase('AFLAM_PICK', _turn(0));
    game = game.onSuggestions({
      'turnIdx': 0,
      'titles': [
        {'id': 't1', 'title': 'الكيف', 'kind': 'film', 'origin': 'arab'},
        {'id': 't2', 'title': 'Titanic', 'kind': 'film', 'origin': 'foreign'},
        {'title': 'no id'},
      ],
      'reshufflesLeft': 3,
    });
    expect(game.suggestions.map((t) => t.id), ['t1', 't2']);
    expect(game.reshufflesLeft, 3);

    // A late answer for another turn changes nothing.
    expect(game.onSuggestions({'turnIdx': 4, 'titles': <Object>[]}).suggestions, hasLength(2));

    game = game.onPhase('AFLAM_ACT', {
      ..._turn(0),
      'prepMs': 5000,
      'hint': {'kind': 'film', 'origin': 'arab', 'words': 1},
    });
    expect(game.suggestions, isEmpty);
    expect(game.prepMs, 5000);
    expect(game.hint, const AflamHint(origin: 'arab', words: 1));
  });

  test('the title is held only by who is sent it, for its own turn', () {
    var game = started.onPhase('AFLAM_ACT', {..._turn(0), 'prepMs': 5000});
    expect(game.secret, isNull);

    game = game.onSecret({
      'turnIdx': 0,
      'title': 'الكيف',
      'kind': 'film',
      'origin': 'arab',
      'pickedBy': 'u3',
      'source': 'list',
    });
    expect(game.secret?.title, 'الكيف');
    expect(game.secret?.turnIdx, 0);

    // The same phase sent again (a resync) keeps it; the next turn drops it.
    expect(game.onPhase('AFLAM_ACT', {..._turn(0), 'prepMs': 5000}).secret?.title, 'الكيف');
    expect(game.onPhase('AFLAM_PICK', _turn(1, team: 1, actor: 'u3')).secret, isNull);
    expect(game.onPhase('AFLAM_ACT', _turn(1, team: 1, actor: 'u3')).secret, isNull);

    // A secret for another turn, or with no title, is not taken.
    expect(
      started.onPhase('AFLAM_ACT', _turn(2)).onSecret({'turnIdx': 1, 'title': 'x'}).secret,
      isNull,
    );
    expect(started.onPhase('AFLAM_ACT', _turn(2)).onSecret({'turnIdx': 2}).secret, isNull);
  });

  test('wrong guesses pile up for the turn and are capped', () {
    var game = started.onPhase('AFLAM_ACT', _turn(0));
    for (var i = 0; i < AflamGame.guessLimit + 5; i++) {
      game = game.onGuessed({'turnIdx': 0, 'userId': 'u2', 'text': 'guess $i'});
    }
    expect(game.guesses, hasLength(AflamGame.guessLimit));
    expect(game.guesses.last.text, 'guess ${AflamGame.guessLimit + 4}');
    expect(
      game.onGuessed({'turnIdx': 3, 'userId': 'u2', 'text': 'late'}).guesses.last.text,
      isNot('late'),
    );
    expect(game.onPhase('AFLAM_PICK', _turn(1, team: 1, actor: 'u3')).guesses, isEmpty);
  });

  test('the result names the title for everyone and moves the score', () {
    var game = started.onPhase('AFLAM_ACT', _turn(0));
    game = game.onPhase('AFLAM_RESULT', {
      ..._turn(0),
      'scores': [1, 0],
      'title': 'الكيف',
      'kind': 'film',
      'origin': 'arab',
      'source': 'list',
      'pickedBy': 'u3',
      'outcome': 'guessed',
      'guessedBy': 'u2',
      'ms': 41000,
    });
    expect(game.scoreOf(0), 1);
    expect(game.result?.title, 'الكيف');
    expect(game.result?.guessed, isTrue);
    expect(game.result?.guessedBy, 'u2');

    // The host puts it right: the same phase again, the other way.
    game = game.onPhase('AFLAM_RESULT', {
      ..._turn(0),
      'scores': [0, 0],
      'title': 'الكيف',
      'outcome': 'timeout',
      'corrected': true,
      'overriddenBy': 'u1',
    });
    expect(game.scoreOf(0), 0);
    expect(game.result?.guessed, isFalse);
    expect(game.result?.corrected, isTrue);

    final skipped = started.onPhase('AFLAM_RESULT', {..._turn(1), 'outcome': 'forfeit'});
    expect(skipped.result?.forfeit, isTrue);
    expect(skipped.result?.title, isNull);
  });

  test('a game that comes back from a pause replays the turn from clean', () {
    var game = started.onPhase('AFLAM_ACT', {..._turn(2), 'prepMs': 5000});
    game = game.onSecret({'turnIdx': 2, 'title': 'الكيف'});
    game = game.onPhase('STARTING', {
      'resumed': true,
      'scores': [2, 1],
      'targetScore': 5,
    });
    expect(game.resumed, isTrue);
    expect(game.secret, isNull);
    expect(game.scores, [2, 1]);
    expect(game.onPhase('AFLAM_PICK', _turn(2)).resumed, isFalse);
    // A phase with no block (the first STARTING, PODIUM) changes nothing.
    expect(game.onPhase('PODIUM', null), game);
  });

  test('the podium names the winner and every title played', () {
    final game = started.onPodium({
      'winnerTeam': 1,
      'scores': [3, 5],
      'turns': [
        {
          'turnIdx': 0,
          'team': 0,
          'actorUserId': 'u1',
          'title': 'الكيف',
          'outcome': 'guessed',
          'ms': 41000,
        },
        {'turnIdx': 1, 'team': 1, 'actorUserId': 'u3', 'title': 'Titanic', 'outcome': 'timeout'},
      ],
    });
    expect(game.winnerTeam, 1);
    expect(game.scores, [3, 5]);
    expect(game.turns.map((t) => t.title), ['الكيف', 'Titanic']);
    expect(started.onPodium(null), started);
  });

  test('a snapshot rebuilds the turn with only what this player may know', () {
    final actor = AflamGame.fromSnapshot({
      'firstTeam': 0,
      'targetScore': 5,
      'scores': [1, 2],
      'winnerTeam': null,
      'turn': {'turnIdx': 3, 'team': 1, 'actorUserId': 'u3', 'pickingTeam': 0},
      'prepMs': 5000,
      'hint': {'kind': 'play', 'origin': 'arab', 'words': 3},
      'secret': {'title': 'مدرسة المشاغبين', 'kind': 'play', 'origin': 'arab', 'source': 'typed'},
      'suggestions': null,
      'result': null,
      'turns': [
        {'turnIdx': 0, 'team': 0, 'actorUserId': 'u1', 'title': 'الكيف', 'outcome': 'guessed'},
      ],
    });
    expect(actor.turnIdx, 3);
    expect(actor.scores, [1, 2]);
    expect(actor.secret?.title, 'مدرسة المشاغبين');
    expect(actor.secret?.turnIdx, 3, reason: 'so the next ACT phase of this turn keeps it');
    expect(actor.hint?.words, 3);
    expect(actor.turns.single.title, 'الكيف');

    final guesser = AflamGame.fromSnapshot({
      'firstTeam': 0,
      'targetScore': 5,
      'scores': [1, 2],
      'turn': {'turnIdx': 3, 'team': 1, 'actorUserId': 'u3', 'pickingTeam': 0},
      'secret': null,
      'suggestions': null,
    });
    expect(guesser.secret, isNull);

    final picker = AflamGame.fromSnapshot({
      'firstTeam': 0,
      'targetScore': 5,
      'scores': [0, 0],
      'turn': {'turnIdx': 0, 'team': 0, 'actorUserId': 'u1', 'pickingTeam': 1},
      'suggestions': {
        'titles': [
          {'id': 't1', 'title': 'الكيف', 'kind': 'film', 'origin': 'arab'},
        ],
        'reshufflesLeft': 2,
      },
    });
    expect(picker.suggestions.single.title, 'الكيف');
    expect(picker.reshufflesLeft, 2);

    // Between turns there is nobody on stage.
    expect(AflamGame.fromSnapshot(const {'turn': null}).turnIdx, -1);
  });
}
