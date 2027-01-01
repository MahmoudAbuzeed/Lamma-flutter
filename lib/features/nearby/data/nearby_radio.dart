import 'dart:async';

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/nearby_code.dart';

part 'nearby_radio.g.dart';

/// What the phone's Bluetooth is wanted for: putting my room on the air, or hearing others'.
enum NearbyUse { share, find }

/// Where the phone stands with a [NearbyUse].
enum NearbyAccess {
  ready,

  /// The player has not been asked; asking shows the system's question.
  ask,

  /// The same before Android 12, whose question is about location: it lets no app scan without.
  askLocation,

  /// The player said no, and only the phone's settings can change it.
  blocked,

  /// Bluetooth is switched off.
  off,

  /// Before Android 12 a scan finds nothing while the phone's location is switched off.
  locationOff,

  /// No Bluetooth here, or none that can do this (a simulator, some older phones).
  unsupported;

  bool get canAsk => this == ask || this == askLocation;
}

/// The one door to the phone's Bluetooth. Only a room's code goes out, inside a UUID
/// ([NearbyCode]): no name of the phone or of the player. Tests override [nearbyRadioProvider].
abstract class NearbyRadio {
  /// Asks the player nothing.
  Future<NearbyAccess> access(NearbyUse use);

  /// Shows the system's question when it can still be asked.
  Future<NearbyAccess> request(NearbyUse use);

  /// Puts [code] on the air in place of any other, until [stopSharing]. False when the phone
  /// refused.
  Future<bool> share(String code);

  /// Takes [code] off the air; nothing happens when another has replaced it.
  Future<void> stopSharing(String code);

  /// The codes around, each again and again while it is still heard. Listening scans.
  Stream<String> get codes;

  /// Bluetooth (or location, where it matters) was switched on or off.
  Stream<void> get changes;

  Future<void> openSettings(NearbyAccess problem);
}

class ChannelNearbyRadio implements NearbyRadio {
  static const _methods = MethodChannel('app.lamma/nearby');
  static const _found = EventChannel('app.lamma/nearby/found');
  static const _changes = EventChannel('app.lamma/nearby/changes');

  String? _sharing;

  Future<NearbyAccess> _access(String method, NearbyUse use) async {
    try {
      final reply = await _methods.invokeMethod<String>(method, use.name);
      return NearbyAccess.values.asNameMap()[reply] ?? NearbyAccess.unsupported;
    } on PlatformException {
      return NearbyAccess.unsupported;
    } on MissingPluginException {
      return NearbyAccess.unsupported;
    }
  }

  @override
  Future<NearbyAccess> access(NearbyUse use) => _access('access', use);

  @override
  Future<NearbyAccess> request(NearbyUse use) => _access('request', use);

  @override
  Future<bool> share(String code) async {
    final uuid = NearbyCode.uuidFor(code);
    if (uuid == null) return false;
    _sharing = code;
    try {
      return await _methods.invokeMethod<bool>('share', uuid) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> stopSharing(String code) async {
    if (_sharing != code) return;
    _sharing = null;
    try {
      await _methods.invokeMethod<void>('stopSharing');
    } on PlatformException {
      // Off the air already.
    } on MissingPluginException {
      // Nothing was ever on it.
    }
  }

  // A channel has one native listener, so each stream is made once and shared.
  @override
  late final Stream<String> codes = _found
      .receiveBroadcastStream(NearbyCode.prefix)
      .map((uuid) => uuid is String ? NearbyCode.codeIn(uuid) : null)
      .where((code) => code != null)
      .cast<String>();

  @override
  late final Stream<void> changes = _changes.receiveBroadcastStream();

  @override
  Future<void> openSettings(NearbyAccess problem) async {
    try {
      await _methods.invokeMethod<bool>('openSettings', problem.name);
    } on PlatformException {
      // The words beside the button say where to go.
    } on MissingPluginException {
      // As above.
    }
  }
}

@Riverpod(keepAlive: true)
NearbyRadio nearbyRadio(Ref ref) => ChannelNearbyRadio();
