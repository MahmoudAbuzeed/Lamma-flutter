import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/blocked_screen.dart';
import '../../features/auth/presentation/email_auth_screens.dart';
import '../../features/auth/presentation/otp_screen.dart';
import '../../features/auth/presentation/phone_code_screen.dart';
import '../../features/boards/presentation/solo_board_screen.dart';
import '../../features/community/presentation/favorites_screen.dart';
import '../../features/curation/presentation/curation_screen.dart';
import '../../features/curation/presentation/pack_review_screens.dart';
import '../../features/dares/presentation/dare_screen.dart';
import '../../features/dares/presentation/dares_screen.dart';
import '../../features/decor/presentation/decor_shop_screen.dart';
import '../../features/discover/presentation/creator_screen.dart';
import '../../features/discover/presentation/discover_screens.dart';
import '../../features/discover/presentation/feed_list_screen.dart';
import '../../features/games/domain/game.dart';
import '../../features/games/presentation/game_screen.dart';
import '../../features/home/presentation/home_tab.dart';
import '../../features/home/presentation/main_shell.dart';
import '../../features/match/presentation/live_match_screen.dart';
import '../../features/moderation/presentation/moderation_screen.dart';
import '../../features/moderation/presentation/watch_room_screen.dart';
import '../../features/modes/presentation/mode_builder_screen.dart';
import '../../features/monetization/data/subscription_repository.dart';
import '../../features/monetization/presentation/plans_screen.dart';
import '../../features/monetization/presentation/premium_section.dart';
import '../../features/occasions/presentation/occasion_screen.dart';
import '../../features/onboarding/presentation/app_mode_chooser_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/onboarding/presentation/splash_screen.dart';
import '../../features/packs/presentation/packs_screens.dart';
import '../../features/party_packs/presentation/my_packs_screen.dart';
import '../../features/party_packs/presentation/pack_editor_screen.dart';
import '../../features/party_packs/presentation/players_packs_screen.dart';
import '../../features/play/presentation/play_screen.dart';
import '../../features/play/presentation/results_screen.dart';
import '../../features/playlists/presentation/playlists_screen.dart';
import '../../features/profile/presentation/debug_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/me_tab.dart';
import '../../features/profile/presentation/settings_screen.dart';
import '../../features/progress/presentation/progress_screens.dart';
import '../../features/quiz/presentation/quiz_detail_screen.dart';
import '../../features/riddles/presentation/riddle_night_screen.dart';
import '../../features/riddles/presentation/riddles_screen.dart';
import '../../features/rooms/presentation/create_room_screen.dart';
import '../../features/rooms/presentation/host_party_screen.dart';
import '../../features/rooms/presentation/quiz_picker_screen.dart';
import '../../features/rooms/presentation/room_lobby_screen.dart';
import '../../features/showdown/presentation/showdown_screen.dart';
import '../../features/social/presentation/blocked_users_screen.dart';
import '../../features/social/presentation/friends_screen.dart';
import '../../features/social/presentation/head_to_head_list_screen.dart';
import '../../features/social/presentation/head_to_head_screen.dart';
import '../../features/studio/presentation/quiz_analytics_screen.dart';
import '../../features/studio/presentation/quiz_editor_screen.dart';
import '../../features/studio/presentation/studio_tab.dart';
import '../../features/topics/presentation/topics_screen.dart';
import '../../shared/widgets/widgets.dart';
import '../analytics/screen_view_observer.dart';
import '../app_mode/app_mode_controller.dart';
import '../auth/auth_state.dart';
import '../flags/feature_flags.dart';
import '../l10n/l10n.dart';
import '../providers/core_providers.dart';
import '../theme/theme.dart';
import 'auth_redirect.dart';
import 'deep_links.dart';
import 'routes.dart';
import 'splash_gate.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Rebuilds redirects when auth changes; the router itself is created once.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  ref.onDispose(refresh.dispose);
  late final GoRouter router;
  late final DeepLinks deepLinks;
  router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.splash,
    debugLogDiagnostics: false,
    refreshListenable: refresh,
    observers: [ScreenViewObserver((screen) => ref.read(analyticsProvider).screenView(screen))],
    redirect: (context, state) {
      final decision = authRedirect(
        auth: ref.read(authControllerProvider),
        uri: state.uri,
        matchedLocation: state.matchedLocation,
        splashOpen: ref.read(splashGateProvider),
        onboarded: ref.read(prefsProvider).onboardingDone,
        pending: ref.read(pendingDeepLinkProvider),
        chooseAppMode: ref.read(appModeChoiceNeededProvider),
      );
      final pending = ref.read(pendingDeepLinkProvider.notifier);
      if (decision.rememberPending != null) pending.set(decision.rememberPending);
      if (decision.consumePending) pending.set(null);
      if (decision.enterParty) {
        unawaited(ref.read(appModeControllerProvider.notifier).set(AppMode.party));
      }
      return decision.location;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: Routes.chooseAppMode, builder: (_, _) => const AppModeChooserScreen()),
      // Only ever redirected: the global redirect sends it to Home in party mode.
      GoRoute(path: Routes.live, redirect: (_, _) => Routes.home),
      GoRoute(
        path: Routes.auth,
        builder: (_, _) => const AuthScreen(),
        routes: [
          GoRoute(
            path: 'login',
            builder: (_, s) => EmailAuthScreen(initialEmail: s.uri.queryParameters['email']),
          ),
          GoRoute(
            path: 'register',
            builder: (_, s) => EmailAuthScreen(
              initialTab: AuthTab.register,
              initialEmail: s.uri.queryParameters['email'],
            ),
          ),
          GoRoute(
            path: 'otp',
            builder: (_, s) => OtpScreen(
              email: s.uri.queryParameters['email'] ?? '',
              guestUpgrade: s.uri.queryParameters['claim'] == '1',
            ),
          ),
          GoRoute(
            path: 'phone',
            builder: (_, s) => PhoneCodeScreen(
              phone: s.uri.queryParameters['phone'] ?? '',
              wait: int.tryParse(s.uri.queryParameters['wait'] ?? '') ?? 60,
              channel: s.uri.queryParameters['channel'],
            ),
          ),
          GoRoute(path: 'blocked', builder: (_, _) => const BlockedScreen()),
          GoRoute(
            path: 'forgot',
            builder: (_, s) => ForgotPasswordScreen(initialEmail: s.uri.queryParameters['email']),
          ),
          GoRoute(
            path: 'reset',
            builder: (_, s) => ResetPasswordScreen(email: s.uri.queryParameters['email'] ?? ''),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomeTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.discover, builder: (_, _) => const DiscoverTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.studio, builder: (_, _) => const StudioTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.me, builder: (_, _) => const MeTab())],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/quiz/:id',
        builder: (_, s) => QuizDetailScreen(
          quizId: s.pathParameters['id']!,
          playContext: s.uri.queryParameters['context'] ?? 'SOLO',
          packId: s.uri.queryParameters['pack'],
          initialModeRef: s.uri.queryParameters['mode'],
        ),
        routes: [
          GoRoute(
            path: 'play',
            builder: (_, s) => PlayScreen(
              quizId: s.pathParameters['id']!,
              modeRef: s.uri.queryParameters['mode'] ?? 'classic',
              playContext: s.uri.queryParameters['context'] ?? 'SOLO',
              packId: s.uri.queryParameters['pack'],
              difficulty: s.uri.queryParameters['difficulty'],
              answers: s.uri.queryParameters['answers'],
              dare: s.uri.queryParameters['dare'],
            ),
          ),
          GoRoute(
            path: 'results',
            builder: (_, s) => ResultsScreen(
              quizId: s.pathParameters['id']!,
              modeRef: s.uri.queryParameters['mode'] ?? 'classic',
              playContext: s.uri.queryParameters['context'] ?? 'SOLO',
              packId: s.uri.queryParameters['pack'],
              difficulty: s.uri.queryParameters['difficulty'],
              answers: s.uri.queryParameters['answers'],
              dare: s.uri.queryParameters['dare'],
            ),
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.search,
        builder: (_, _) => const SearchScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/discover/list',
        builder: (_, s) => FeedListScreen(feed: s.uri.queryParameters['feed'] ?? 'popular'),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/r/:code',
        builder: (_, s) =>
            RoomJoinScreen(code: s.pathParameters['code']!, inviteCode: s.uri.queryParameters['i']),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.dares,
        builder: (_, _) => const DaresScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/d/:code',
        builder: (_, s) => DareScreen(code: s.pathParameters['code']!),
      ),
      GoRoute(
        path: '/f/:code',
        redirect: (_, s) => Uri(
          path: Routes.friends,
          queryParameters: {'invite': s.pathParameters['code']},
        ).toString(),
      ),
      // Above `/room/:id`, which would otherwise read these as room ids.
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/room/new',
        builder: (_, s) => CreateRoomScreen(
          quizId: s.uri.queryParameters['quiz'],
          modeRef: s.uri.queryParameters['mode'],
          difficulty: s.uri.queryParameters['difficulty'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/room/host',
        builder: (_, s) => HostPartyScreen(
          quizId: s.uri.queryParameters['quiz'],
          modeRef: s.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.quizPicker,
        builder: (_, s) => QuizPickerScreen(forParty: s.uri.queryParameters['party'] == '1'),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/players-packs',
        builder: (_, s) => PlayersPacksScreen(
          pick: s.uri.queryParameters['pick'] == '1',
          forParty: s.uri.queryParameters['party'] == '1',
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.myPacks,
        builder: (_, _) => const MyPacksScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.packNew,
        builder: (_, _) => const PackEditorScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/party-pack/:id',
        builder: (_, s) => PackEditorScreen(quizId: s.pathParameters['id']),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/room/:id',
        builder: (_, s) => RoomLobbyScreen(
          roomId: s.pathParameters['id']!,
          code: s.uri.queryParameters['code'],
          inviteCode: s.uri.queryParameters['i'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/match/:id',
        builder: (_, s) => LiveMatchScreen(
          matchId: s.pathParameters['id']!,
          roomId: s.uri.queryParameters['room'],
          showdown: s.uri.queryParameters['showdown'] == '1',
          party: s.uri.queryParameters['party'] == '1',
          aflam: s.uri.queryParameters['aflam'] == '1',
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.showdown,
        builder: (_, _) => const ShowdownScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.badges,
        builder: (_, _) => const BadgesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.league,
        builder: (_, _) => const LeagueScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.history,
        builder: (_, _) => const HistoryScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/discover/category/:id',
        builder: (_, s) => CategoryScreen(categoryId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.friends,
        builder: (_, s) => FriendsScreen(inviteCode: s.uri.queryParameters['invite']),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.headToHead,
        builder: (_, _) => const HeadToHeadListScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '${Routes.headToHead}/:userId',
        builder: (_, s) => HeadToHeadScreen(userId: s.pathParameters['userId']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.favorites,
        builder: (_, _) => const FavoritesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.reviewQueue,
        builder: (_, _) => const ReviewQueueScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/admin/review/:id',
        builder: (_, s) => ReviewPackScreen(quizId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.moderation,
        builder: (_, _) => const ModerationScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/moderation/watch/:id',
        builder: (_, s) => WatchRoomScreen(roomId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.curation,
        builder: (_, _) => const CurationScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.plans,
        // A link to it lands Home while the store is closed to the account.
        redirect: (_, _) => ref.read(storeOpenProvider) ? null : Routes.home,
        builder: (_, _) => const PlansScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/games/:key',
        // A link to a game this build does not have opens Home.
        redirect: (_, s) => GameKey.of(s.pathParameters['key']) == null ? Routes.home : null,
        builder: (_, s) => GameScreen(game: GameKey.of(s.pathParameters['key'])!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/games/:key/play',
        redirect: (_, s) {
          final game = GameKey.of(s.pathParameters['key']);
          if (game == null) return Routes.home;
          return game.board == null || !ref.read(flagProvider(game.flag))
              ? Routes.game(game.wire)
              : null;
        },
        builder: (_, s) => SoloBoardScreen(
          game: GameKey.of(s.pathParameters['key'])!,
          dare: s.uri.queryParameters['dare'],
          set: s.uri.queryParameters['set'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.decor,
        redirect: (_, _) => ref.read(flagProvider(FlagKeys.coinsStore)) ? null : Routes.home,
        builder: (_, _) => const DecorShopScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/party-pack/:id/occasion',
        redirect: (_, _) => ref.read(flagProvider(FlagKeys.occasionKit)) ? null : Routes.myPacks,
        builder: (_, s) => OccasionScreen(quizId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.riddles,
        redirect: (_, _) => ref.read(flagProvider(FlagKeys.ramadanNights)) ? null : Routes.home,
        builder: (_, _) => const RiddlesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '${Routes.riddles}/:night',
        redirect: (_, s) =>
            int.tryParse(s.pathParameters['night'] ?? '') == null ? Routes.riddles : null,
        builder: (_, s) => RiddleNightScreen(night: int.parse(s.pathParameters['night']!)),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.topics,
        builder: (_, _) => const TopicsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.premium,
        builder: (_, _) => const PremiumScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.packs,
        builder: (_, _) => const PacksScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) => PackScreen(packId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/creator/:username',
        builder: (_, s) => CreatorScreen(username: s.pathParameters['username']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.editProfile,
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.playlists,
        builder: (_, _) => const PlaylistsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.modes,
        builder: (_, _) => const ModesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/studio/modes/new',
        builder: (_, _) => const ModeBuilderScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/studio/modes/:id',
        builder: (_, s) => ModeBuilderScreen(modeId: s.pathParameters['id']),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/studio/quiz/:id',
        builder: (_, s) => QuizEditorScreen(quizId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/studio/quiz/:id/analytics',
        builder: (_, s) => QuizAnalyticsScreen(
          quizId: s.pathParameters['id']!,
          title: s.uri.queryParameters['title'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: Routes.settings,
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(path: 'debug', builder: (_, _) => const DebugScreen()),
          GoRoute(path: 'blocked', builder: (_, _) => const BlockedUsersScreen()),
        ],
      ),
    ],
    errorBuilder: (context, state) => const NotFoundScreen(),
  );
  deepLinks = DeepLinks(router);
  unawaited(deepLinks.start());
  ref.onDispose(deepLinks.dispose);
  return router;
});

/// Where a signed-out user was heading (deep link); replayed after sign-in.
class PendingDeepLink extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final pendingDeepLinkProvider = NotifierProvider<PendingDeepLink, String?>(PendingDeepLink.new);

class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Ref ref) {
    _sub = ref.listen(authControllerProvider, (_, _) => notifyListeners());
    _gate = ref.listen(splashGateProvider, (_, _) => notifyListeners());
  }

  late final ProviderSubscription<AuthState> _sub;
  late final ProviderSubscription<bool> _gate;

  @override
  void dispose() {
    _sub.close();
    _gate.close();
    super.dispose();
  }
}

/// What an unknown path lands on: a way back, and a way Home.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LammaScaffold(
      appBar: const LammaAppBar(),
      body: Center(
        child: EmptyState(
          title: l10n.pageNotFound,
          mood: MascotMood.thinking,
          actionLabel: l10n.tabHome,
          actionIcon: LammaIcons.homeActive,
          onAction: () => context.go(Routes.home),
        ),
      ),
    );
  }
}
