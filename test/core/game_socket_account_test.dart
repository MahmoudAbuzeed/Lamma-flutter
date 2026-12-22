import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/token_store.dart';

/// No token, so the socket under test never opens a connection.
class _NoTokens extends TokenStore {
  @override
  String? get accessToken => null;
  @override
  String? get refreshToken => null;
}

class _Auth extends AuthController {
  @override
  AuthState build() => const SignedOut();

  void become(AuthState next) => state = next;
}

SignedIn _as(User user, {String token = 'a'}) =>
    SignedIn(Session(user: user, accessToken: token, refreshToken: 'r'));

void main() {
  late ProviderContainer container;
  late _Auth auth;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(_NoTokens()),
        authControllerProvider.overrideWith(_Auth.new),
      ],
    );
    addTearDown(container.dispose);
    auth = container.read(authControllerProvider.notifier) as _Auth;
  });

  test('nobody signed in, no socket', () {
    expect(container.read(gameSocketProvider), isNull);
  });

  test('a guest who signs in to their own account gets a connection of that account', () {
    auth.become(_as(const User(id: 'g1', name: 'Sara', isGuest: true)));
    final guests = container.read(gameSocketProvider);
    expect(guests, isNotNull);

    auth.become(_as(const User(id: 'u1', name: 'Sara')));
    final members = container.read(gameSocketProvider);
    expect(members, isNotNull);
    expect(members, isNot(same(guests)));
  });

  test('the same account keeps its connection through a new token or profile', () {
    auth.become(_as(const User(id: 'u1', name: 'Sara')));
    final socket = container.read(gameSocketProvider);

    auth.become(
      _as(
        const User(id: 'u1', name: 'Sara A.', xp: 40),
        token: 'b',
      ),
    );
    expect(container.read(gameSocketProvider), same(socket));

    // A guest made into an account keeps the user id, so the connection too.
    auth.become(
      _as(
        const User(id: 'u1', name: 'Sara A.', username: 'sara'),
        token: 'c',
      ),
    );
    expect(container.read(gameSocketProvider), same(socket));
  });

  test('signing out drops it', () {
    auth.become(_as(const User(id: 'u1', name: 'Sara')));
    expect(container.read(gameSocketProvider), isNotNull);
    auth.become(const SignedOut());
    expect(container.read(gameSocketProvider), isNull);
  });
}
