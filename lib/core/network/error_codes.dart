/// Error codes from the handoff's Appendix A that the app branches on.
abstract final class ErrorCodes {
  static const unauthorized = 'UNAUTHORIZED';
  static const forbidden = 'FORBIDDEN';
  static const notFound = 'NOT_FOUND';
  static const validation = 'VALIDATION';
  static const rateLimited = 'RATE_LIMITED';
  static const internal = 'INTERNAL';
  static const sessionSignedOut = 'SESSION_SIGNED_OUT';
  static const invalidCredentials = 'INVALID_CREDENTIALS';
  static const otpLocked = 'OTP_LOCKED';
  static const guestRestricted = 'GUEST_RESTRICTED';
  static const emailAlreadyRegistered = 'EMAIL_ALREADY_REGISTERED';

  /// The account is banned; `…_REASON` carries `params.reason`.
  static const accountSuspended = 'ACCOUNT_SUSPENDED';
  static const accountSuspendedReason = 'ACCOUNT_SUSPENDED_REASON';
  static const Set<String> suspended = {accountSuspended, accountSuspendedReason};

  static const warningNotFound = 'WARNING_NOT_FOUND';
  static const superAdminRequired = 'SUPER_ADMIN_REQUIRED';
  static const moderationProtected = 'MODERATION_PROTECTED';

  static const phoneAuthOff = 'PHONE_AUTH_OFF';
  static const phoneAuthUnavailable = 'PHONE_AUTH_UNAVAILABLE';
  static const phoneInvalid = 'PHONE_INVALID';
  static const phoneCountryUnsupported = 'PHONE_COUNTRY_UNSUPPORTED';
  static const phoneUnreachable = 'PHONE_UNREACHABLE';
  static const phoneCodeCooldown = 'PHONE_CODE_COOLDOWN';
  static const phoneCodeLimit = 'PHONE_CODE_LIMIT';

  static const roomsOff = 'ROOMS_OFF';
  static const roomLobbyOff = 'ROOM_LOBBY_OFF';
  static const roomNotListed = 'ROOM_NOT_LISTED';
  static const roomUnavailable = 'ROOM_UNAVAILABLE';
  static const alreadyInRoom = 'ALREADY_IN_ROOM';
  static const joinRequestNotNeeded = 'JOIN_REQUEST_NOT_NEEDED';
  static const joinRequestCooldown = 'JOIN_REQUEST_COOLDOWN';
  static const joinRequestNotFound = 'JOIN_REQUEST_NOT_FOUND';
  static const roomCallCooldown = 'ROOM_CALL_COOLDOWN';
  static const showdownOff = 'SHOWDOWN_OFF';
  static const livekitOff = 'LIVEKIT_OFF';
  static const modeBuilderOff = 'MODE_BUILDER_OFF';
  static const featureUnavailable = 'FEATURE_UNAVAILABLE';
  static const aiPacksOff = 'AI_PACKS_OFF';
  static const guestPlayOff = 'GUEST_PLAY_OFF';

  static const roomSizePlan = 'ROOM_SIZE_PLAN';
  static const aiDraftQuota = 'AI_DRAFT_QUOTA';
  static const premiumRequired = 'PREMIUM_REQUIRED';
  static const occasionKitNeeded = 'OCCASION_KIT_NEEDED';

  static const aiUnavailable = 'AI_UNAVAILABLE';
  static const speechUnavailable = 'SPEECH_UNAVAILABLE';

  static const bingoCardRequired = 'BINGO_CARD_REQUIRED';
  static const bingoPoolTooSmall = 'BINGO_POOL_TOO_SMALL';
  static const disputeLimit = 'DISPUTE_LIMIT';

  /// Codes that mean "this entry point should be hidden", never shown as errors.
  static const Set<String> flagOff = {
    roomsOff,
    roomLobbyOff,
    showdownOff,
    livekitOff,
    modeBuilderOff,
    featureUnavailable,
    aiPacksOff,
    guestPlayOff,
    phoneAuthOff,
  };

  /// Codes that mean the provider is off: a normal state, show the manual path.
  static const Set<String> providerOff = {aiUnavailable, speechUnavailable};

  /// Codes that mean "this needs a bigger plan": the paywall is offered in
  /// their place while the store is open to the account.
  static const Set<String> upgrade = {roomSizePlan, aiDraftQuota, premiumRequired};
}
