import 'auth_state.dart';

/// Something a player can do that may call for an account.
enum AccountAction {
  publishQuiz,
  aiDraft,
  comment,
  sendFriendRequest,
  subscribe,
  editProfile,
  joinLeague,
}

/// The actions a guest must sign in for. Everything else stays open to guests.
///
/// The first five are refused by the server for a guest (`GUEST_RESTRICTED`),
/// so leaving one out only swaps the sign-in sheet for an error.
const Set<AccountAction> accountRequired = {
  AccountAction.publishQuiz,
  AccountAction.aiDraft,
  AccountAction.comment,
  AccountAction.sendFriendRequest,
  AccountAction.subscribe,
  AccountAction.editProfile,
  // The server never places a guest in a league.
  AccountAction.joinLeague,
};

/// Whether [auth] has to sign in before doing [action].
bool needsAccount(AuthState auth, AccountAction action) =>
    auth.isGuest && accountRequired.contains(action);
