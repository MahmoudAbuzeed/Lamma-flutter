import 'package:shared_preferences/shared_preferences.dart';

/// Small typed facade over SharedPreferences for per-device settings.
class Prefs {
  Prefs(this._prefs);

  static Future<Prefs> load() async => Prefs(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  static const _onboardingDone = 'onboarding_done';
  static const _ageConfirmed = 'age_confirmed';
  static const _locale = 'locale';
  static const _theme = 'theme_mode';
  static const _look = 'theme_look';
  static const _sound = 'sound';
  static const _haptics = 'haptics';
  static const _heartbeat = 'timer_heartbeat';
  static const _reduceMotion = 'reduce_motion';
  static const _numerals = 'numerals';
  static const _flagsCache = 'flags_cache';
  static const _analyticsQueue = 'analytics_queue';
  static const _userCache = 'user_cache';
  static const _pendingPlays = 'pending_plays';
  static const _unsyncedDrafts = 'unsynced_drafts';
  static const _historyCache = 'history_cache';
  static const _dailySeenDate = 'daily_seen_date';
  static const _playDifficulty = 'play_difficulty';
  static const _appMode = 'app_mode';
  static const _purchasePending = 'purchase_pending_since';
  static const _pushAsked = 'push_asked';
  static const _lastPhoneCountry = 'last_phone_country';
  static const _typeChoices = 'type_choices';
  static const _stickerPackSent = 'sticker_pack_sent';
  static const _nearbyWanted = 'nearby_wanted_';
  static const _createdRooms = 'created_rooms';
  static const _settledRooms = 'settled_rooms';

  bool get onboardingDone => _prefs.getBool(_onboardingDone) ?? false;

  /// Whether the player was asked about notifications in the app's own words.
  bool get pushAsked => _prefs.getBool(_pushAsked) ?? false;
  Future<void> setPushAsked(bool v) => _prefs.setBool(_pushAsked, v);
  Future<void> setOnboardingDone(bool v) => _prefs.setBool(_onboardingDone, v);

  /// The country the player last asked a phone code in (ISO code).
  String? get lastPhoneCountry => _prefs.getString(_lastPhoneCountry);
  Future<void> setLastPhoneCountry(String v) => _prefs.setString(_lastPhoneCountry, v);

  bool get ageConfirmed => _prefs.getBool(_ageConfirmed) ?? false;
  Future<void> setAgeConfirmed(bool v) => _prefs.setBool(_ageConfirmed, v);

  String? get locale => _prefs.getString(_locale);
  Future<void> setLocale(String? v) =>
      v == null ? _prefs.remove(_locale) : _prefs.setString(_locale, v);

  String? get themeMode => _prefs.getString(_theme);
  Future<void> setThemeMode(String v) => _prefs.setString(_theme, v);

  String? get themeLook => _prefs.getString(_look);
  Future<void> setThemeLook(String v) => _prefs.setString(_look, v);

  /// Choice questions are answered by typing rather than picking.
  bool get typeChoices => _prefs.getBool(_typeChoices) ?? false;
  Future<void> setTypeChoices(bool v) => _prefs.setBool(_typeChoices, v);

  /// Version of the sticker pack last handed to WhatsApp on iPhone, which never says whether
  /// it has one.
  String? get stickerPackSent => _prefs.getString(_stickerPackSent);
  Future<void> setStickerPackSent(String v) => _prefs.setString(_stickerPackSent, v);

  /// The player's switch for putting their room on the air (`share`) or hearing others' (`find`).
  bool nearbyWanted(String use) => _prefs.getBool('$_nearbyWanted$use') ?? true;
  Future<void> setNearbyWanted(String use, {required bool on}) =>
      _prefs.setBool('$_nearbyWanted$use', on);

  /// Ids of the rooms made on this phone, newest first.
  List<String> get createdRooms => _prefs.getStringList(_createdRooms) ?? const [];
  Future<void> setCreatedRooms(List<String> v) => _prefs.setStringList(_createdRooms, v);

  /// Nearby rooms not to bring up again, each `id|since` (epoch ms).
  List<String> get settledRooms => _prefs.getStringList(_settledRooms) ?? const [];
  Future<void> setSettledRooms(List<String> v) => _prefs.setStringList(_settledRooms, v);

  bool get sound => _prefs.getBool(_sound) ?? true;
  Future<void> setSound(bool v) => _prefs.setBool(_sound, v);

  bool get haptics => _prefs.getBool(_haptics) ?? true;
  Future<void> setHaptics(bool v) => _prefs.setBool(_haptics, v);

  bool get timerHeartbeat => _prefs.getBool(_heartbeat) ?? true;
  Future<void> setTimerHeartbeat(bool v) => _prefs.setBool(_heartbeat, v);

  bool get reduceMotion => _prefs.getBool(_reduceMotion) ?? false;
  Future<void> setReduceMotion(bool v) => _prefs.setBool(_reduceMotion, v);

  /// UTC day (`yyyy-mm-dd`) whose Daily Dose was already opened on this device.
  String? get dailySeenDate => _prefs.getString(_dailySeenDate);
  Future<void> setDailySeenDate(String v) => _prefs.setString(_dailySeenDate, v);

  /// Wire value of the level last picked for solo play and new rooms.
  String? get playDifficulty => _prefs.getString(_playDifficulty);
  Future<void> setPlayDifficulty(String v) => _prefs.setString(_playDifficulty, v);

  /// `AppMode` name the player chose at the entry (solo or party); null until they choose.
  String? get appMode => _prefs.getString(_appMode);
  Future<void> setAppMode(String? v) =>
      v == null ? _prefs.remove(_appMode) : _prefs.setString(_appMode, v);

  /// When the store took a payment the server had not confirmed yet (epoch
  /// ms); null once it has. While set, the plan is read by asking the server
  /// to check the store again.
  int? get purchasePendingSince => _prefs.getInt(_purchasePending);
  Future<void> setPurchasePendingSince(int? v) =>
      v == null ? _prefs.remove(_purchasePending) : _prefs.setInt(_purchasePending, v);

  String? get numerals => _prefs.getString(_numerals);
  Future<void> setNumerals(String? v) =>
      v == null ? _prefs.remove(_numerals) : _prefs.setString(_numerals, v);

  String? get flagsCache => _prefs.getString(_flagsCache);
  Future<void> setFlagsCache(String v) => _prefs.setString(_flagsCache, v);

  String? get userCache => _prefs.getString(_userCache);
  Future<void> setUserCache(String? v) =>
      v == null ? _prefs.remove(_userCache) : _prefs.setString(_userCache, v);

  List<String> get analyticsQueue => _prefs.getStringList(_analyticsQueue) ?? const [];
  Future<void> setAnalyticsQueue(List<String> v) => _prefs.setStringList(_analyticsQueue, v);

  /// Finished plays that could not reach the server, as JSON strings.
  List<String> get pendingPlays => _prefs.getStringList(_pendingPlays) ?? const [];
  Future<void> setPendingPlays(List<String> v) => _prefs.setStringList(_pendingPlays, v);

  /// Studio edits not yet saved on the server: JSON map of quiz id → draft.
  String? get unsyncedDrafts => _prefs.getString(_unsyncedDrafts);
  Future<void> setUnsyncedDrafts(String v) => _prefs.setString(_unsyncedDrafts, v);

  /// Last `GET /me/plays` page, shown when offline.
  String? get historyCache => _prefs.getString(_historyCache);
  Future<void> setHistoryCache(String? v) =>
      v == null ? _prefs.remove(_historyCache) : _prefs.setString(_historyCache, v);
}
