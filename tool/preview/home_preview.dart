// Offline preview of Home's two sides inside the tab bar, for the simulator or a device,
// without the backend:
//   flutter run -d "iPhone 17" -t tool/preview/home_preview.dart --dart-define-from-file=env/dev.json
// The page has no controls of its own, so a screenshot is the screen a player sees. It is
// driven from outside:
//   dart run tool/drive/drive.dart <vm-service-url> data side=party -- data invite=1 -- screenshot out.png
// Switches (several in one message, separated by commas):
//   side=solo|party · invite=0|1 · live=0|1 · played=0|1 · reward=0|1 (coins, streak, XP and
//   a finished mission, as after a play) · guest=0|1 · friends=0|1 · locale=en|ar|ar_EG ·
//   dark=0|1 · look=classic|blossom · motion=full|reduced|off · text=<scale>
// Every route but Home is a stub page, so a tap can be followed there and back.
import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/analytics/analytics_service.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/home/presentation/home_tab.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/party_packs/data/party_packs.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Scene {
  const _Scene({
    this.invite = false,
    this.live = false,
    this.played = false,
    this.reward = false,
    this.guest = false,
    this.friends = true,
    this.locale = const Locale('ar', 'EG'),
    this.dark = false,
    this.look = LammaLook.classic,
    this.motion = MotionScale.full,
    this.text = 1,
    this.generation = 0,
  });

  final bool invite;
  final bool live;
  final bool played;
  final bool reward;
  final bool guest;
  final bool friends;
  final Locale locale;
  final bool dark;
  final LammaLook look;
  final MotionScale motion;
  final double text;

  /// Bumped when the providers must start over (another account, another side from prefs).
  final int generation;

  bool get arabic => locale.languageCode == 'ar';

  _Scene copyWith({
    bool? invite,
    bool? live,
    bool? played,
    bool? reward,
    bool? guest,
    bool? friends,
    Locale? locale,
    bool? dark,
    LammaLook? look,
    MotionScale? motion,
    double? text,
    int? generation,
  }) => _Scene(
    invite: invite ?? this.invite,
    live: live ?? this.live,
    played: played ?? this.played,
    reward: reward ?? this.reward,
    guest: guest ?? this.guest,
    friends: friends ?? this.friends,
    locale: locale ?? this.locale,
    dark: dark ?? this.dark,
    look: look ?? this.look,
    motion: motion ?? this.motion,
    text: text ?? this.text,
    generation: generation ?? this.generation,
  );
}

final _scene = ValueNotifier(const _Scene());

Future<String> _command(String? message) async {
  var next = _scene.value;
  for (final part in (message ?? '').split(',')) {
    final at = part.indexOf('=');
    if (at < 0) continue;
    final key = part.substring(0, at).trim();
    final value = part.substring(at + 1).trim();
    final on = value == '1' || value == 'true';
    switch (key) {
      case 'side':
        await (await SharedPreferences.getInstance()).setString('app_mode', value);
        next = next.copyWith(generation: next.generation + 1);
      case 'invite':
        next = next.copyWith(invite: on);
      case 'live':
        next = next.copyWith(live: on);
      case 'played':
        next = next.copyWith(played: on);
      case 'reward':
        next = next.copyWith(reward: on);
      case 'friends':
        next = next.copyWith(friends: on);
      case 'guest':
        next = next.copyWith(guest: on, generation: next.generation + 1);
      case 'locale':
        final tags = value.split('_');
        next = next.copyWith(locale: Locale(tags[0], tags.length > 1 ? tags[1] : null));
      case 'dark':
        next = next.copyWith(dark: on);
      case 'look':
        next = next.copyWith(look: LammaLook.values.byName(value));
      case 'motion':
        next = next.copyWith(motion: MotionScale.values.byName(value));
      case 'text':
        next = next.copyWith(text: double.parse(value));
      default:
        return 'unknown switch $key';
    }
  }
  _scene.value = next;
  return 'ok';
}

class _SilentAnalytics extends Mock implements AnalyticsService;

class _Auth extends AuthController {
  _Auth(this.initial);

  final AuthState initial;

  @override
  AuthState build() => initial;
}

class _Invites extends PendingInvites {
  @override
  List<PendingInvite> build() => [
    if (_scene.value.invite)
      PendingInvite(
        roomCode: '482913',
        inviteCode: 'INV',
        kind: 'invite',
        fromName: _scene.value.arabic ? 'عمر' : 'Omar',
        body: _scene.value.arabic ? 'سهرة الخميس' : 'Thursday night',
        receivedAt: DateTime.now(),
      ),
  ];
}

QuizCard _quiz(String id, String ar, String en, {bool premium = false, int plays = 1240}) =>
    QuizCard(
      id: id,
      title: _scene.value.arabic ? ar : en,
      lang: _scene.value.arabic ? 'ar-EG' : 'en',
      format: QuizFormat.classic,
      itemCount: 12,
      estimatedSeconds: 180,
      plays: plays,
      isPremium: premium,
    );

List<QuizCard> _premium() => [
  _quiz('g1', 'إفيهات الأفلام', 'Film one-liners', premium: true, plays: 9200),
  _quiz('g2', 'أغاني التسعينات', 'Songs of the nineties', premium: true, plays: 4100),
  _quiz('g3', 'مين قال كده؟', 'Who said it?', premium: true, plays: 2650),
];

Daily _daily() {
  final s = _scene.value;
  return Daily(
    quiz: _quiz('d1', 'النهارده في التاريخ', 'Today in history'),
    played: s.played ? const {'score': 400, 'correct': 4, 'total': 6} : null,
    missions: [
      Mission(
        id: 'm1',
        slug: 'play-3',
        title: s.arabic ? 'العب ٣ كويزات' : 'Play 3 quizzes',
        rule: const {'count': 3},
        progress: s.reward ? 3 : 2,
        rewardXp: 50,
        rewardCoins: 10,
        completedAt: s.reward ? DateTime.now() : null,
      ),
      Mission(
        id: 'm2',
        slug: 'perfect-1',
        title: s.arabic ? 'جاوب كويز من غير غلطة' : 'Finish a quiz with no mistake',
        rule: const {'count': 1},
        rewardXp: 80,
        rewardCoins: 20,
      ),
      Mission(
        id: 'm3',
        slug: 'live-1',
        title: s.arabic ? 'العب جولة مع صحابك' : 'Play a round with friends',
        rule: const {'count': 1, 'metric': 'live_matches'},
        rewardXp: 60,
        rewardCoins: 15,
      ),
    ],
  );
}

Progress _progress() {
  final reward = _scene.value.reward;
  return Progress(
    xp: reward ? 5310 : 5240,
    coins: reward ? 12400 : 12340,
    level: 17,
    xpIntoLevel: reward ? 260 : 190,
    xpForNextLevel: 450,
    streak: Streak(currentStreak: reward ? 9 : 8, playedToday: reward, freezesAvailable: 1),
  );
}

List<Friend> _friends() {
  final s = _scene.value;
  if (!s.friends) return const [];
  String name(String ar, String en) => s.arabic ? ar : en;
  return [
    Friend(
      id: 'f1',
      name: name('عمر', 'Omar'),
      presence: const Presence(status: 'online'),
    ),
    Friend(
      id: 'f2',
      name: name('سلمى', 'Salma'),
      presence: const Presence(status: 'online'),
    ),
    Friend(
      id: 'f3',
      name: name('يوسف', 'Youssef'),
      presence: const Presence(status: 'online'),
    ),
    Friend(id: 'f4', name: name('هنا', 'Hana')),
    Friend(id: 'f5', name: name('كريم', 'Karim')),
  ];
}

List<RoomSummary> _rooms() {
  final s = _scene.value;
  return [
    if (s.live)
      RoomSummary(
        id: 'r-live',
        code: '771204',
        title: s.arabic ? 'دوري الشلة' : 'The crew league',
        status: 'IN_MATCH',
        members: 5,
      ),
    RoomSummary(
      id: 'r1',
      code: '482913',
      title: s.arabic ? 'سهرة الجمعة' : 'Friday night',
      members: 3,
      myRole: 'HOST',
    ),
  ];
}

Mode _mode(String slug, [Map<String, dynamic> rules = const {}]) =>
    Mode(id: 'mode-$slug', slug: slug, name: slug, isOfficial: true, rules: rules);

final _modes = [
  _mode('classic'),
  _mode('speed-run', {
    'timer': {'kind': 'perItem', 'seconds': 5},
  }),
  _mode('minefield', {
    'minefield': {'enabled': true, 'lives': 3},
  }),
  _mode('sudden-death', {'suddenDeath': true}),
];

const _flagsOn = [
  FlagKeys.rooms,
  FlagKeys.party,
  FlagKeys.studio,
  FlagKeys.showdown,
  FlagKeys.aflam,
  FlagKeys.voiceCalls,
  FlagKeys.videoRooms,
  FlagKeys.dailyDose,
  FlagKeys.aiPacks,
  FlagKeys.publicRooms,
];

Future<void> main() async {
  enableFlutterDriverExtension(handler: _command);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Preview());
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _scene,
    builder: (context, scene, _) =>
        _Scope(key: ValueKey(scene.generation), guest: scene.guest, scene: scene),
  );
}

/// One life of the providers: a new one starts when the account or the stored side changes.
class _Scope extends StatefulWidget {
  const _Scope({required this.guest, required this.scene, super.key});

  final bool guest;
  final _Scene scene;

  @override
  State<_Scope> createState() => _ScopeState();
}

class _ScopeState extends State<_Scope> {
  late final Future<Prefs> _prefs = Prefs.load();

  late final _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _Shell()),
      GoRoute(
        path: '/:rest(.*)',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: Text(state.uri.toString())),
          body: Center(
            child: TextButton(
              key: const ValueKey('preview-back'),
              onPressed: () => context.pop(),
              child: const Text('Back'),
            ),
          ),
        ),
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    return FutureBuilder(
      future: _prefs,
      builder: (context, prefs) {
        if (!prefs.hasData) return const SizedBox.shrink();
        return ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs.data!),
            tokenStoreProvider.overrideWithValue(TokenStore()),
            analyticsProvider.overrideWithValue(_SilentAnalytics()),
            gameSocketProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(
              () => _Auth(
                SignedIn(
                  Session(
                    user: widget.guest
                        ? const User(id: 'g1', name: '', isGuest: true)
                        : const User(id: 'u1', name: 'محمود أبو زيد', username: 'mahmoud'),
                    accessToken: 'a',
                    refreshToken: 'r',
                  ),
                ),
              ),
            ),
            for (final key in _flagsOn) flagProvider(key).overrideWithValue(true),
            flagProvider(FlagKeys.roomLobby).overrideWithValue(false),
            pendingInvitesProvider.overrideWith(_Invites.new),
            dailyProvider.overrideWith((ref) async => _daily()),
            progressProvider.overrideWith((ref) async => _progress()),
            friendsProvider.overrideWith((ref) async => _friends()),
            friendRequestsProvider.overrideWith(
              (ref) async => const FriendRequests(
                incoming: [
                  FriendRequest(id: 'q1', from: {'id': 'u9', 'name': 'Hana'}),
                ],
              ),
            ),
            myRoomsProvider.overrideWith((ref) async => _rooms()),
            publicRoomsProvider.overrideWith((ref) async => const Paged<RoomSummary>(items: [])),
            premiumPreviewProvider.overrideWith((ref) async => _premium()),
            premiumPicksProvider(formats: partyFormatsQuery)
                .overrideWith((ref) async => _premium()),
            entitlementsProvider.overrideWith(
              (ref) async => const Entitlements(capabilities: {Capability.premiumPacks: true}),
            ),
            discoverFeedProvider.overrideWith(
              (ref) async => DiscoverFeed(
                featured: [
                  _quiz('f1', 'عواصم أفريقيا', 'Capitals of Africa'),
                  _quiz('f2', 'نجوم الكورة', 'Football stars'),
                  _quiz('f3', 'أكلات مصرية', 'Egyptian dishes'),
                ],
                forYou: [
                  _quiz('y1', 'أفلام مصرية', 'Egyptian films'),
                  _quiz('y2', 'علوم وفضاء', 'Science and space'),
                ],
              ),
            ),
            topicsPreviewProvider.overrideWith(
              (ref) async => [_quiz('t1', 'جغرافيا', 'Geography')],
            ),
            playHistoryProvider.overrideWith(
              (ref) async => (
                page: Paged(
                  items: [
                    PlayHistoryEntry(
                      id: 'h1',
                      correct: 4,
                      total: 6,
                      quiz: _quiz('r1', 'تاريخ مصر الحديث', 'Modern Egypt'),
                    ),
                    PlayHistoryEntry(
                      id: 'h2',
                      correct: 7,
                      total: 10,
                      quiz: _quiz('r2', 'أعلام الدول', 'Flags of the world'),
                    ),
                  ],
                ),
                fromCache: false,
              ),
            ),
            modesProvider().overrideWith((ref) async => _modes),
          ],
          child: _Refresh(
            scene: scene,
            child: MaterialApp.router(
              routerConfig: _router,
              debugShowCheckedModeBanner: false,
              theme: buildLammaTheme(scene.dark ? Brightness.dark : Brightness.light, scene.look),
              locale: scene.locale,
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: L10n.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scene.text)),
                child: MotionScope(scale: scene.motion, child: child!),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Reloads what a play would: the data is read again where it stands, as after a refresh.
class _Refresh extends ConsumerStatefulWidget {
  const _Refresh({required this.scene, required this.child});

  final _Scene scene;
  final Widget child;

  @override
  ConsumerState<_Refresh> createState() => _RefreshState();
}

class _RefreshState extends ConsumerState<_Refresh> {
  @override
  void didUpdateWidget(_Refresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    final was = oldWidget.scene;
    // A provider cannot be invalidated while the tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reload(was, widget.scene);
    });
  }

  void _reload(_Scene was, _Scene now) {
    final language = was.locale != now.locale;
    if (language || was.invite != now.invite) ref.invalidate(pendingInvitesProvider);
    if (language || was.live != now.live) ref.invalidate(myRoomsProvider);
    if (language || was.friends != now.friends) ref.invalidate(friendsProvider);
    if (language || was.played != now.played || was.reward != now.reward) {
      ref.invalidate(dailyProvider);
    }
    if (was.reward != now.reward) ref.invalidate(progressProvider);
    if (language) {
      ref
        ..invalidate(discoverFeedProvider)
        ..invalidate(premiumPreviewProvider)
        ..invalidate(premiumPicksProvider)
        ..invalidate(topicsPreviewProvider)
        ..invalidate(playHistoryProvider);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Home inside the tab bar, as the app's shell draws it.
class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LammaBackground(
      ambient: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: StatusBarScrim(
          child: BottomBarScrim(
            child: IndexedStack(
              index: _tab == 0 ? 0 : 1,
              children: [
                const HomeTab(),
                Center(child: Text(const ['', 'Discover', 'Studio', 'Me'][_tab])),
              ],
            ),
          ),
        ),
        bottomNavigationBar: LammaNavBar(
          selectedIndex: _tab,
          onSelect: (i) => setState(() => _tab = i),
          items: [
            LammaNavItem(
              label: l10n.tabHome,
              icon: LammaIcons.home,
              activeIcon: LammaIcons.homeActive,
              badge: _scene.value.invite ? 1 : 0,
            ),
            LammaNavItem(
              label: l10n.tabDiscover,
              icon: LammaIcons.discover,
              activeIcon: LammaIcons.discoverActive,
            ),
            LammaNavItem(
              label: l10n.tabStudio,
              icon: LammaIcons.studio,
              activeIcon: LammaIcons.studioActive,
            ),
            LammaNavItem(
              label: l10n.tabMe,
              icon: LammaIcons.me,
              activeIcon: LammaIcons.meActive,
              badge: 1,
            ),
          ],
        ),
      ),
    );
  }
}
