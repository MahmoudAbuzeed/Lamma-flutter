import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/features/moderation/data/moderation_repository.dart';
import 'package:lamma/features/moderation/domain/moderation_models.dart';
import 'package:lamma/features/moderation/presentation/moderation_screen.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Moderation extends Mock implements ModerationRepository;

void main() {
  test('a private room comes without its code, and with the watch its report opens', () {
    final room = ModRoom.fromJson(const {
      'id': 'r1',
      'code': null,
      'watch': {'reports': 2, 'until': null},
    });
    expect(room.code, '');
    expect(room.watch!.reports, 2);
    expect(ModRoom.fromJson(const {'id': 'r2', 'watch': null}).watch, isNull);
  });

  testWidgets('only a reported room offers Watch', (tester) async {
    final repo = _Moderation();
    when(
      () => repo.rooms(
        search: any(named: 'search'),
        cursor: any(named: 'cursor'),
      ),
    ).thenAnswer(
      (_) async => const Paged(
        items: [
          ModRoom(id: 'r1', title: 'Reported one', watch: ModRoomWatch()),
          ModRoom(id: 'r2', title: 'Quiet one'),
        ],
      ),
    );
    await pumpScreen(
      tester,
      const ModerationScreen(),
      overrides: [moderationRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pumpAndSettle();
    expect(find.text('Quiet one'), findsOneWidget);
    expect(find.byKey(const ValueKey('mod-watch-r1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mod-watch-r2')), findsNothing);
  });
}
