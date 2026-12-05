final _defaultGuestName = RegExp(r'^(Guest|ضيف)( \d{4})?$');
final _defaultPlayerName = RegExp(r'^(Player|لاعب) \d{4}$');

/// The name the server gives a guest who did not choose one ("Guest", or "Guest 4821" /
/// "ضيف 4821" from contracts 0.21.0).
bool isDefaultGuestName(String name) {
  final n = name.trim();
  return n.isEmpty || _defaultGuestName.hasMatch(n);
}

/// A name the server made up: a guest's, or a phone account's that was sent none
/// ("Player 4821" / "لاعب 4821", contracts 0.24.0).
bool isServerGivenName(String name) =>
    isDefaultGuestName(name) || _defaultPlayerName.hasMatch(name.trim());
