import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/features/social/presentation/blocked_users_screen.dart';

import '../../helpers/pump_screen.dart';

class _Blocked extends BlockedUsers {
  _Blocked(this.people);

  final List<Friend> people;
  final unblocked = <String>[];

  @override
  Future<List<Friend>> build() async => people;

  @override
  Future<void> unblock(String userId) async {
    unblocked.add(userId);
    state = AsyncData([...?state.value?.where((f) => f.id != userId)]);
  }
}

void main() {
  testWidgets('lists the people I blocked and takes a block back', (tester) async {
    final blocked = _Blocked(const [
      Friend(id: 'u2', name: 'Omar'),
      Friend(id: 'u3', name: 'Salma'),
    ]);
    await pumpScreen(
      tester,
      const BlockedUsersScreen(),
      overrides: [blockedUsersProvider.overrideWith(() => blocked)],
    );
    expect(find.text('Blocked people'), findsOneWidget);
    expect(find.text('Omar'), findsOneWidget);
    expect(find.text('Salma'), findsOneWidget);

    await tester.tap(find.text('Unblock').first);
    await settle(tester);
    expect(blocked.unblocked, ['u2']);
    expect(find.text('Omar'), findsNothing);
    expect(find.text('Salma'), findsOneWidget);
  });

  testWidgets('says so when no one is blocked', (tester) async {
    await pumpScreen(
      tester,
      const BlockedUsersScreen(),
      overrides: [blockedUsersProvider.overrideWith(() => _Blocked(const []))],
    );
    expect(find.text("You haven't blocked anyone."), findsOneWidget);
  });
}
