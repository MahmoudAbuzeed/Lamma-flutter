/// The player's choice of look, a second axis beside light / dark. Not a game mode and not
/// the app mode: it changes colours and decoration only.
enum LammaLook {
  classic,
  blossom;

  static LammaLook fromWire(String? wire) =>
      LammaLook.values.firstWhere((l) => l.name == wire, orElse: () => LammaLook.classic);
}
