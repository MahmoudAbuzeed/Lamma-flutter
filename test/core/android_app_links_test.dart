import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android opens invite links only when the manifest says so: a room link
/// shared on WhatsApp came up as "page not found" before these were in place.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();

  String? hostOf(String flavor) {
    final env = jsonDecode(File('env/$flavor.json').readAsStringSync()) as Map;
    return Uri.tryParse(env['APP_LINK_BASE'] as String? ?? '')?.host;
  }

  test("Flutter's own deep linking is off, so lamma://r/CODE reaches app_links whole", () {
    expect(
      manifest,
      contains('<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>'),
    );
  });

  test('the https invite links of APP_LINK_BASE open the app, verified', () {
    expect(manifest, contains('<intent-filter android:autoVerify="true">'));
    expect(manifest, contains(r'<data android:host="${appLinkHost}"/>'));
    expect(manifest, contains('<data android:pathPrefix="/r/"/>'));
    expect(manifest, contains('<data android:pathPrefix="/f/"/>'));
    expect(manifest, contains('<data android:pathPrefix="/d/"/>'));
    final host = RegExp(r'manifestPlaceholders\["appLinkHost"\] = "([^"]+)"')
        .firstMatch(gradle)
        ?.group(1);
    expect(host, hostOf('prod'));
    expect(host, hostOf('remote'));
    final ios = File('ios/Flutter/AppLinks.xcconfig').readAsStringSync();
    expect(ios, contains('APP_LINK_HOST = $host'));
  });
}
