import 'dart:convert';

/// `GET /feature-flags`. A missing flag is ON, except the money, AI-pack and
/// phone sign-in flags, which are OFF unless explicitly true (fail-closed).
class FeatureFlags {
  const FeatureFlags(this.raw);

  factory FeatureFlags.fromJson(dynamic json) {
    final map = <String, bool>{};
    if (json is List) {
      for (final row in json) {
        if (row is Map && row['key'] is String) map[row['key'] as String] = row['enabled'] == true;
      }
    } else if (json is Map) {
      json.forEach((k, v) {
        if (v is bool) {
          map[k as String] = v;
        } else if (v is Map && v['enabled'] is bool) {
          map[k as String] = v['enabled'] as bool;
        }
      });
    }
    return FeatureFlags(map);
  }

  factory FeatureFlags.fromCache(String? cached) {
    if (cached == null) return FeatureFlags.empty;
    try {
      return FeatureFlags(
        (jsonDecode(cached) as Map<String, dynamic>).map((k, v) => MapEntry(k, v == true)),
      );
    } catch (_) {
      return FeatureFlags.empty;
    }
  }

  static const FeatureFlags empty = FeatureFlags({});

  final Map<String, bool> raw;

  static const Set<String> defaultOff = {
    FlagKeys.subscription,
    FlagKeys.paymentRevenuecat,
    FlagKeys.paymentPaymob,
    FlagKeys.coinsStore,
    FlagKeys.gifting,
    FlagKeys.aiPacks,
    FlagKeys.phoneAuth,
    FlagKeys.aflam,
    FlagKeys.roomLobby,
    FlagKeys.teamPlay,
    FlagKeys.reactions,
    FlagKeys.gameWhereIsIt,
    FlagKeys.gameHiddenPicture,
    FlagKeys.gameQuickEye,
    FlagKeys.gameSpotDifference,
    FlagKeys.gameMemoryPairs,
    FlagKeys.gameDrawGuess,
    FlagKeys.ramadanNights,
    FlagKeys.roomEvening,
    FlagKeys.scoreDares,
    FlagKeys.gameSets,
    FlagKeys.occasionKit,
  };

  bool isOn(String key) => raw[key] ?? !defaultOff.contains(key);

  String toCache() => jsonEncode(raw);

  FeatureFlags withOverride(String key, bool? value) {
    final next = Map<String, bool>.of(raw);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return FeatureFlags(next);
  }
}

abstract final class FlagKeys {
  static const rooms = 'rooms';
  static const videoRooms = 'video_rooms';

  /// Computed by the server: false while it has no LiveKit, so no call can be joined.
  static const voiceCalls = 'voice_calls';
  static const publicRooms = 'public_rooms';
  static const showdown = 'showdown';

  /// Entry points of the hosted party mode.
  static const party = 'party';
  static const studio = 'studio';
  static const modeBuilder = 'mode_builder';
  static const playlists = 'playlists';
  static const dailyDose = 'daily_dose';
  static const leagues = 'leagues';
  static const badges = 'badges';
  static const push = 'push';
  static const guestPlay = 'guest_play';
  static const aiDrafts = 'ai_drafts';
  static const aiHost = 'ai_host';
  static const aiReferee = 'ai_referee';
  static const handwritingInput = 'handwriting_input';
  static const voiceInput = 'voice_input';
  static const audioPrompts = 'audio_prompts';
  static const videoPrompts = 'video_prompts';
  static const signupCaptcha = 'signup_captcha';
  static const subscription = 'subscription';
  static const paymentRevenuecat = 'payment_revenuecat';
  static const paymentPaymob = 'payment_paymob';

  /// «محل لمّة»: decorations for the coins missions give (contracts 0.48.0).
  static const coinsStore = 'coins_store';
  static const gifting = 'gifting';
  static const aiPacks = 'ai_packs';

  /// Computed by the server: true only while an admin turned it on and a code can be sent.
  static const phoneAuth = 'phone_auth';

  /// Computed by the server: true only while an admin turned it on and video calls work.
  static const aflam = 'aflam';

  /// Computed by the server: rooms on Home with requests to join private ones (contracts 0.38).
  static const roomLobby = 'room_lobby';

  /// Two teams answering together (the mode `teams`); a server that does not name it has none.
  static const teamPlay = 'team_play';

  /// Throwing a tomato or a heart at a player in a room (contracts 0.43).
  static const reactions = 'reactions';

  /// The games of the shelf, one switch each (`GET /games`).
  static const gameWhereIsIt = 'game_where_is_it';
  static const gameHiddenPicture = 'game_hidden_picture';
  static const gameQuickEye = 'game_quick_eye';
  static const gameSpotDifference = 'game_spot_difference';
  static const gameMemoryPairs = 'game_memory_pairs';
  static const gameDrawGuess = 'game_draw_guess';

  /// A month of nightly riddles («فوازير لمّة»).
  static const ramadanNights = 'ramadan_nights';

  /// «سهرة»: four short games in a row from one tap (contracts 0.47.0).
  static const roomEvening = 'room_evening';

  /// «ابعت تحدّي»: the round just played, kept a day behind a link.
  static const scoreDares = 'score_dares';

  /// Extra sets of the games, premium (contracts 0.48.0).
  static const gameSets = 'game_sets';

  /// «طقم المناسبة»: a private pack dressed for somebody's day.
  static const occasionKit = 'occasion_kit';

  /// Rooms found over Bluetooth. The server does not name it, so it is on; a flag by this name
  /// would switch it off everywhere.
  static const nearbyRooms = 'nearby_rooms';

  static const List<String> all = [
    rooms,
    videoRooms,
    publicRooms,
    showdown,
    party,
    studio,
    modeBuilder,
    playlists,
    dailyDose,
    leagues,
    badges,
    push,
    guestPlay,
    aiDrafts,
    aiHost,
    aiReferee,
    handwritingInput,
    voiceInput,
    audioPrompts,
    videoPrompts,
    signupCaptcha,
    subscription,
    paymentRevenuecat,
    paymentPaymob,
    coinsStore,
    gifting,
    aiPacks,
    phoneAuth,
    aflam,
    roomLobby,
    teamPlay,
    reactions,
    gameWhereIsIt,
    gameHiddenPicture,
    gameQuickEye,
    gameSpotDifference,
    gameMemoryPairs,
    gameDrawGuess,
    ramadanNights,
    roomEvening,
    gameSets,
    occasionKit,
    scoreDares,
    nearbyRooms,
  ];
}
