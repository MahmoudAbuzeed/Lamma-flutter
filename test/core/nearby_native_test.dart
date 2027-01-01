import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// An iPhone app that touches Bluetooth with no reason in its Info.plist is closed by iOS, and a
/// Swift file outside the Xcode project is never built: both show only on a phone.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('iPhone: the reason is there, in both languages, and the files are in the project', () {
    const key = 'NSBluetoothAlwaysUsageDescription';
    expect(read('ios/Runner/Info.plist'), contains('<key>$key</key>'));
    for (final language in ['ar', 'en']) {
      expect(read('ios/Runner/$language.lproj/InfoPlist.strings'), contains('$key = "'));
    }
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    expect(project, contains('NearbyRadio.swift in Sources'));
    expect(project, contains('InfoPlist.strings in Resources'));
    expect(read('ios/Runner/AppDelegate.swift'), contains('NearbyRadio.register'));
  });

  test('iPhone: no background mode for Bluetooth is asked for', () {
    expect(read('ios/Runner/Info.plist'), isNot(contains('bluetooth-')));
  });

  test('Android: scanning is declared as not for location, and location is for old phones', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(
      manifest,
      matches(RegExp(r'BLUETOOTH_SCAN"\s+android:usesPermissionFlags="neverForLocation"')),
    );
    expect(manifest, contains('android.permission.BLUETOOTH_ADVERTISE'));
    expect(manifest, matches(RegExp(r'ACCESS_FINE_LOCATION"\s+android:maxSdkVersion="30"')));
    expect(manifest, matches(RegExp(r'hardware\.bluetooth_le"\s+android:required="false"')));
  });

  test('both sides speak on the same channels', () {
    for (final side in [
      'android/app/src/main/kotlin/app/lamma/lamma/NearbyRadio.kt',
      'ios/Runner/NearbyRadio.swift',
      'lib/features/nearby/data/nearby_radio.dart',
    ]) {
      final source = read(side);
      for (final channel in ['nearby', 'nearby/found', 'nearby/changes']) {
        expect(source, matches(RegExp('''["']app.lamma/$channel["']''')), reason: side);
      }
    }
  });
}
