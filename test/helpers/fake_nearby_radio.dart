import 'dart:async';

import 'package:lamma/features/nearby/data/nearby_radio.dart';

/// The phone's Bluetooth, in a test's hands: [set] says how it stands, [hear] is a phone nearby.
class FakeNearbyRadio implements NearbyRadio {
  FakeNearbyRadio({NearbyAccess share = NearbyAccess.ready, NearbyAccess find = NearbyAccess.ready})
    : _now = {NearbyUse.share: share, NearbyUse.find: find};

  final Map<NearbyUse, NearbyAccess> _now;
  final _changes = StreamController<void>.broadcast();
  late final _codes = StreamController<String>.broadcast(onListen: () => scans += 1);

  /// What the system's question is answered with.
  NearbyAccess answer = NearbyAccess.ready;

  /// The phone refuses to broadcast.
  bool refuses = false;

  final requests = <NearbyUse>[];
  final shared = <String>[];
  final opened = <NearbyAccess>[];

  /// The code on the air now.
  String? onAir;

  /// How many times a scan was started.
  int scans = 0;

  bool get scanning => _codes.hasListener;

  void hear(String code) => _codes.add(code);

  void failScan() => _codes.addError(StateError('scan'));

  void set(NearbyUse use, NearbyAccess access) {
    _now[use] = access;
    _changes.add(null);
  }

  @override
  Future<NearbyAccess> access(NearbyUse use) async => _now[use]!;

  @override
  Future<NearbyAccess> request(NearbyUse use) async {
    requests.add(use);
    return _now[use] = answer;
  }

  @override
  Future<bool> share(String code) async {
    shared.add(code);
    if (refuses) return false;
    onAir = code;
    return true;
  }

  @override
  Future<void> stopSharing(String code) async {
    if (onAir == code) onAir = null;
  }

  @override
  Stream<String> get codes => _codes.stream;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> openSettings(NearbyAccess problem) async => opened.add(problem);
}
