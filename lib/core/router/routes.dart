/// Route paths. Builders keep ids out of string literals in widgets.
abstract final class Routes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const auth = '/auth';

  /// Sign-in for a signed-in guest; the redirect lets this one through and the
  /// auth screens pop back to wherever the guest came from.
  static const authUpgrade = '/auth?upgrade=1';
  static const login = '/auth/login';
  static const register = '/auth/register';

  /// Where a guest who chose email lands: they are making an account, not
  /// returning to one.
  static const registerUpgrade = '/auth/register?upgrade=1';
  static const otp = '/auth/otp';

  /// The code a phone number got, `?phone=<E.164>&wait=<seconds>`.
  static const phoneCode = '/auth/phone';
  static const forgot = '/auth/forgot';

  /// A banned account's screen; reached only by the redirect.
  static const blocked = '/auth/blocked';
  static const reset = '/auth/reset';

  /// The two doors (solo, party), shown once before Home.
  static const chooseAppMode = '/start';

  static const home = '/home';
  static const discover = '/discover';

  /// A legacy link path with no screen of its own: it opens Home on the party side.
  static const live = '/live';
  static const studio = '/studio';
  static const me = '/me';

  static const settings = '/settings';
  static const debug = '/settings/debug';
  static const blockedUsers = '/settings/blocked';
  static const editProfile = '/me/edit';
  static const badges = '/me/badges';
  static const league = '/me/league';
  static const history = '/me/history';
  static const search = '/discover/search';

  /// Full list behind a Discover feed rail ([feed] is a `DiscoverFeed` slice name).
  static String discoverList(String feed) =>
      Uri(path: '/discover/list', queryParameters: {'feed': feed}).toString();

  static const favorites = '/me/favorites';
  static const curation = '/curation';

  /// Admins: players' quizzes waiting for review, and one of them.
  static const reviewQueue = '/admin/review';
  static String reviewPack(String quizId) => '/admin/review/$quizId';
  static const packs = '/packs';

  /// Every topic (a quiz played a round at a time from a pool of questions).
  static const topics = '/topics';

  /// A game's own page ([key] as in `GET /games`): how it is played, then alone or with friends.
  static String game(String key) => '/games/$key';

  /// A game with no quiz, played alone.
  /// [dare] is the code of the dare whose round it is, and [set] the extra set it is dealt from.
  static String gamePlay(String key, {String? dare, String? set}) {
    final q = {'dare': ?dare, 'set': ?set};
    return Uri(path: '/games/$key/play', queryParameters: q.isEmpty ? null : q).toString();
  }

  /// «محل لمّة»: what coins buy.
  static const decor = '/decor';

  /// The dares I sent and answered, and one of them: the link a dare is sent as.
  static const dares = '/dares';
  static String dare(String code) => '/d/$code';

  /// The month of nightly riddles, and one night of it.
  static const riddles = '/riddles';
  static String riddle(int night) => '/riddles/$night';

  /// Every premium pack, and what they are to this player.
  static const premium = '/premium';
  static const plans = '/plans';

  /// Quiz detail; [context] and [packId] carry a Daily Dose or AI pack play through.
  static String quiz(String id, {String? context, String? modeId, String? packId}) {
    final q = <String, String>{'context': ?context, 'mode': ?modeId, 'pack': ?packId};
    return Uri(path: '/quiz/$id', queryParameters: q.isEmpty ? null : q).toString();
  }

  static String play(
    String id,
    String modeId, {
    String context = 'SOLO',
    String? packId,
    String? difficulty,
    String? answers,
    String? dare,
  }) => Uri(
    path: '/quiz/$id/play',
    queryParameters: {
      'mode': modeId,
      'context': context,
      'pack': ?packId,
      'difficulty': ?difficulty,
      'answers': ?answers,
      'dare': ?dare,
    },
  ).toString();

  static String results(
    String id,
    String modeId, {
    String context = 'SOLO',
    String? packId,
    String? difficulty,
    String? answers,
    String? dare,
  }) => Uri(
    path: '/quiz/$id/results',
    queryParameters: {
      'mode': modeId,
      'context': context,
      'pack': ?packId,
      'difficulty': ?difficulty,
      'answers': ?answers,
      'dare': ?dare,
    },
  ).toString();

  static String pack(String id) => '/packs/$id';
  static String category(String id) => '/discover/category/$id';
  static String creator(String username) => '/creator/$username';
  static String room(String id) => '/room/$id';

  /// New room, optionally with the host's quiz and mode already picked.
  static String createRoom({String? quizId, String? modeRef, String? difficulty}) {
    final q = <String, String>{'quiz': ?quizId, 'mode': ?modeRef, 'difficulty': ?difficulty};
    return Uri(path: '/room/new', queryParameters: q.isEmpty ? null : q).toString();
  }

  /// Host a party on a quiz: who can join, how many questions, how long each.
  static String hostParty({String? quizId, String? modeRef}) {
    final q = <String, String>{'quiz': ?quizId, 'mode': ?modeRef};
    return Uri(path: '/room/host', queryParameters: q.isEmpty ? null : q).toString();
  }

  static const quizPicker = '/room/pick-quiz';

  /// The picker for a party: my packs and Lamma's party packs first, and only
  /// the formats a party plays.
  static const partyQuizPicker = '$quizPicker?party=1';

  /// Every players' pack, most played first. [pick] pops with the chosen
  /// card; [party] keeps the formats a party plays.
  static String playersPacks({bool pick = false, bool party = false}) {
    final q = <String, String>{if (pick) 'pick': '1', if (party) 'party': '1'};
    return Uri(path: '/players-packs', queryParameters: q.isEmpty ? null : q).toString();
  }

  /// My own question packs for parties, and making or editing one (not the AI
  /// packs under /packs).
  static const myPacks = '/party-packs';
  static const packNew = '/party-pack/new';
  static String partyPack(String id) => '/party-pack/$id';

  /// «طقم المناسبة» on one of my packs.
  static String occasion(String id) => '/party-pack/$id/occasion';
  static String roomByCode(String code, {String? invite}) =>
      '/r/$code${invite == null ? '' : '?i=$invite'}';
  static String match(String id) => '/match/$id';

  /// A room's match; [party] and [aflam] open that game's screens without
  /// waiting for the rules.
  static String roomMatch(
    String id, {
    required String roomId,
    bool party = false,
    bool aflam = false,
  }) => Uri(
    path: '/match/$id',
    queryParameters: {'room': roomId, if (party) 'party': '1', if (aflam) 'aflam': '1'},
  ).toString();
  static const showdown = '/showdown';
  static const friends = '/friends';

  /// The record between me and other players, and the one with [userId].
  static const headToHead = '/head-to-head';
  static String headToHeadWith(String userId) => '/head-to-head/$userId';

  /// A super admin's tools (handoff 12.1), and watching one room unseen.
  static const moderation = '/moderation';
  static String modWatch(String roomId) => '/moderation/watch/$roomId';
  static const modes = '/studio/modes';
  static const playlists = '/me/playlists';
  static String studioQuiz(String id) => '/studio/quiz/$id';
  static String studioAnalytics(String id, {String? title}) => Uri(
    path: '/studio/quiz/$id/analytics',
    queryParameters: title == null ? null : {'title': title},
  ).toString();
  static String modeBuilder([String? id]) => id == null ? '/studio/modes/new' : '/studio/modes/$id';
}
