/// How the player uses the app: alone, or with other people. Chosen once at the entry and
/// switched from Home.
///
/// Not a game ruleset (`Mode`) and not a play's `PlayContext`: it only decides what Home shows
/// and which action a quiz page leads with.
enum AppMode {
  solo,
  party;

  static AppMode? tryParse(String? name) {
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}
